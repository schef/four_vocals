class_name Main extends Control

var swipe_in_progress: bool = false
var swipe_start_position: int = 0
var swipe_sensitivity: float = 0

@onready var _sheet_viewport: Control = %SheetViewport
@onready var _sheet_background: ColorRect = %SheetBackground
@onready var _sheet_texture_rect: TextureRect = %SheetTextureRect
@onready var _playback_cursor: ColorRect = %PlaybackCursor
@onready var screen_theme_green_button: Button = %ScreenThemeGreenButton
@onready var screen_theme_white_button: Button = %ScreenThemeWhiteButton
@onready var screen_theme_blue_button: Button = %ScreenThemeBlueButton
@onready var screen_theme_pink_button: Button = %ScreenThemePinkButton
@onready var screen_theme_yellow_button: Button = %ScreenThemeYellowButton
@onready var speed_value_label: Label = %SpeedValueLabel
@onready var speed_gauge: Control = %SpeedGauge

@onready var soprano = $AudioStreamPlayerSoprano
@onready var alt = $AudioStreamPlayerAlt
@onready var tenor = $AudioStreamPlayerTenor
@onready var bass = $AudioStreamPlayerBass
@onready var backing_track = $AudioStreamPlayerBackingTrack
@onready var original_voices = $AudioStreamPlayerOriginalVoices
@onready var button_push_player = $AudioStreamPlayerButtonPush
@onready var button_release_player = $AudioStreamPlayerButtonRelease

@onready var texture_button_play = %PlayButton
@onready var button_speed = %SpeedButton
@onready var check_button_soprano = %SopranoButton
@onready var check_button_alt = %AltButton
@onready var check_button_tenor = %TenorButton
@onready var check_button_bass = %BassButton
@onready var check_button_backing_track = %BackingTrackButton
@onready var check_button_original_voices = %OriginalVoicesButton
@onready var button_title = %IntonationButton
@onready var button_mark = %MarkButton

@onready var song = Song.new()

var mute = -80.0
var unmute = 0.0
var bpm = 0.0
var beat_in_measure = 4
var beat_duration = 0.0
var from_bar = 0
var from_beat = 0
var to_bar = 0
var to_beat = 0
var audio_start_bar = 0
var audio_start_beat = 0
var audio_track_start_positions: Dictionary = {}
var stream_length = 0
var max_beat = 0
var is_title_pressed = false
var intonation_end_position = 0.0
var intonation_voices: Array = []
var intonation_voice_index = 0
var intonation_start_position = 0.0
var intonation_start_bar = 0
var intonation_start_beat = 0
var intonation_pause_until = 0.0
var scroll_speed = 0
var scroll_is_bar_mode = false
var current_location = 0
var tap_start_position = Vector2.ZERO
var tap_drag_threshold = 20.0
var active_touches: Dictionary = {}
var pinch_distance = 0.0
var song_metadata: Dictionary = {}
var song_bars: Array = []
var song_marks: Array = []
var score_width = 1.0
var score_height = 1.0
var score_scale = 1.0
var score_offset_x = 0.0
var pan_measure_index = -1
var pan_start_offset_x = 0.0
var speed_variants = ["100", "80", "60"]
var speed_factors = [1.0, 0.8, 0.6]
var speed_variant_index = 0
var zoom_factor = 0.7
var min_zoom_factor = 0.25
var max_zoom_factor = 3.0
var zoom_step = 0.1
var normal_button_modulate = Color(1, 1, 1, 1)
var active_intonation_button_modulate = Color(0.811765, 0.447059, 1.0, 1.0)
var voice_button_normal_style: StyleBox = null
var voice_button_hover_style: StyleBox = null
var voice_button_pressed_style: StyleBox = null
var voice_button_font_color = Color(1, 1, 1, 1)
var voice_button_font_hover_color = Color(1, 1, 1, 1)
var voice_button_font_pressed_color = Color(1, 1, 1, 1)
var mark_button_press_started_at = 0.0
var mark_button_long_press_threshold = 0.5
var mark_button_long_press_handled = false
var screen_theme_colors = [
	Color(0.521569, 0.65098, 0.462745, 1),
	Color(0.86, 0.88, 0.82, 1),
	Color(0.56, 0.78, 0.92, 1),
	Color(0.94, 0.62, 0.78, 1),
	Color(0.92, 0.82, 0.42, 1),
]
var screen_theme_buttons: Array = []
var screen_theme_color_index = 0

func _ready():
	_sheet_viewport.gui_input.connect(_on_sheet_texture_rect_gui_input)	
	_sheet_viewport.resized.connect(_update_score_layout)
	Engine.max_fps = 30
	texture_button_play.toggled.connect(self._on_button_play_toggled)
	button_title.toggled.connect(self._on_title_toggled)
	button_speed.pressed.connect(self._on_speed_button_pressed)
	button_mark.button_down.connect(self._on_mark_button_down)
	button_mark.button_up.connect(self._on_mark_button_up)
	_load_song_metadata()
	_load_score()
	_update_score_layout()
	button_push_player.stream = load("res://source/audio/ui/casete_player_button_push.ogg")
	button_release_player.stream = load("res://source/audio/ui/casete_player_button_release.ogg")
	button_push_player.volume_db = linear_to_db(0.4)
	button_release_player.volume_db = linear_to_db(0.4)
	_connect_toggle_button_sound(texture_button_play)
	_connect_press_button_sound(button_speed)
	_connect_toggle_button_sound(check_button_soprano)
	_connect_toggle_button_sound(check_button_alt)
	_connect_toggle_button_sound(check_button_tenor)
	_connect_toggle_button_sound(check_button_bass)
	_connect_toggle_button_sound(check_button_backing_track)
	_connect_toggle_button_sound(check_button_original_voices)
	_connect_toggle_button_sound(button_title)
	_connect_press_button_sound(button_mark)
	button_speed.button_up.connect(_on_non_toggle_button_up.bind(button_speed))
	button_mark.button_up.connect(_on_non_toggle_button_up.bind(button_mark))
	_setup_screen_theme_buttons()
	
	_load_audio_streams()
	_update_speed_button_text()
	_set_button_action_mode(texture_button_play)
	_set_button_action_mode(button_speed)
	_set_button_action_mode(check_button_soprano)
	_set_button_action_mode(check_button_alt)
	_set_button_action_mode(check_button_tenor)
	_set_button_action_mode(check_button_bass)
	_set_button_action_mode(check_button_backing_track)
	_set_button_action_mode(check_button_original_voices)
	_set_button_action_mode(button_title)
	_set_button_action_mode(button_mark)
	_capture_voice_button_theme()
	
	check_button_soprano.connect("toggled", Callable(self, "_on_volume_changed").bind(soprano))
	check_button_alt.connect("toggled", Callable(self, "_on_volume_changed").bind(alt))
	check_button_tenor.connect("toggled", Callable(self, "_on_volume_changed").bind(tenor))
	check_button_bass.connect("toggled", Callable(self, "_on_volume_changed").bind(bass))
	check_button_backing_track.connect("toggled", Callable(self, "_on_volume_changed").bind(backing_track))
	check_button_original_voices.connect("toggled", Callable(self, "_on_volume_changed").bind(original_voices))
	_apply_volume_button_states()
	_set_from(0, 0)
	max_beat = _get_audio_end_total_beat()
	if song_bars.is_empty():
		_set_to(floori(float(max_beat) / float(beat_in_measure)), posmod(max_beat, beat_in_measure))
	else:
		_set_to(_get_max_bar_index(), 0)
	_update_playback_cursor(0.0)

func _capture_voice_button_theme():
	voice_button_normal_style = check_button_soprano.get_theme_stylebox("normal")
	voice_button_hover_style = check_button_soprano.get_theme_stylebox("hover")
	voice_button_pressed_style = check_button_soprano.get_theme_stylebox("pressed")
	voice_button_font_color = check_button_soprano.get_theme_color("font_color")
	voice_button_font_hover_color = check_button_soprano.get_theme_color("font_hover_color")
	voice_button_font_pressed_color = check_button_soprano.get_theme_color("font_pressed_color")

func _setup_screen_theme_buttons():
	screen_theme_buttons = [
		screen_theme_green_button,
		screen_theme_white_button,
		screen_theme_blue_button,
		screen_theme_pink_button,
		screen_theme_yellow_button,
	]
	for index in range(screen_theme_buttons.size()):
		var button = screen_theme_buttons[index]
		button.pressed.connect(_on_screen_theme_button_pressed.bind(index))
		_connect_press_button_sound(button)
		_set_button_action_mode(button)
		button.button_up.connect(_on_non_toggle_button_up.bind(button))
	_apply_screen_theme_color(0)

func _on_screen_theme_button_pressed(index):
	_apply_screen_theme_color(index)

func _apply_screen_theme_color(index):
	screen_theme_color_index = index
	var screen_color = screen_theme_colors[screen_theme_color_index]
	if _sheet_background.material is ShaderMaterial:
		var shader_material: ShaderMaterial = _sheet_background.material
		shader_material.set_shader_parameter("background_color", screen_color)
		shader_material.set_shader_parameter("grid_color", Color(screen_color.r * 0.10, screen_color.g * 0.16, screen_color.b * 0.10, 0.08))
	_update_screen_theme_button_styles()

func _update_screen_theme_button_styles():
	for index in range(screen_theme_buttons.size()):
		var button = screen_theme_buttons[index]
		var is_selected = index == screen_theme_color_index
		var style = _create_screen_theme_button_style(screen_theme_colors[index], is_selected)
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_stylebox_override("hover", style)
		button.add_theme_stylebox_override("pressed", style)
		button.add_theme_stylebox_override("hover_pressed", style)

func _create_screen_theme_button_style(screen_color: Color, is_selected: bool):
	var style = StyleBoxFlat.new()
	style.bg_color = screen_color
	style.corner_radius_top_left = 14
	style.corner_radius_top_right = 14
	style.corner_radius_bottom_right = 14
	style.corner_radius_bottom_left = 14
	style.shadow_color = Color(screen_color.r, screen_color.g, screen_color.b, 0.65)
	style.shadow_size = 6
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	if is_selected:
		style.border_color = Color(0.98, 1.0, 0.9, 1)
	else:
		style.border_color = Color(0, 0, 0, 0.8)
	return style

func _load_audio_streams():
	var suffix = ""
	if speed_variants[speed_variant_index] != "100":
		suffix = "_" + speed_variants[speed_variant_index]
	soprano.stream = load("%s/soprano%s.ogg" % [song.audio_location, suffix])
	alt.stream = load("%s/alt%s.ogg" % [song.audio_location, suffix])
	tenor.stream = load("%s/tenor%s.ogg" % [song.audio_location, suffix])
	bass.stream = load("%s/bass%s.ogg" % [song.audio_location, suffix])
	backing_track.stream = load("%s/backing_track%s.ogg" % [song.audio_location, suffix])
	original_voices.stream = load("%s/original_voices%s.ogg" % [song.audio_location, suffix])
	_update_stream_length()
	_update_beat_duration()
	max_beat = _get_audio_end_total_beat()

func _update_stream_length():
	stream_length = 0.0
	if soprano.stream != null:
		if soprano.stream.get_length() > stream_length:
			stream_length = soprano.stream.get_length()
	if alt.stream != null:
		if alt.stream.get_length() > stream_length:
			stream_length = alt.stream.get_length()
	if tenor.stream != null:
		if tenor.stream.get_length() > stream_length:
			stream_length = tenor.stream.get_length()
	if bass.stream != null:
		if bass.stream.get_length() > stream_length:
			stream_length = bass.stream.get_length()
	if backing_track.stream != null:
		if backing_track.stream.get_length() > stream_length:
			stream_length = backing_track.stream.get_length()
	if original_voices.stream != null:
		if original_voices.stream.get_length() > stream_length:
			stream_length = original_voices.stream.get_length()

func _update_speed_button_text():
	button_speed.text = ""
	speed_value_label.text = "%s%%" % speed_variants[speed_variant_index]
	speed_gauge.set_speed_percent(float(speed_variants[speed_variant_index]))

func _connect_toggle_button_sound(button: BaseButton):
	button.toggled.connect(_on_any_toggle_button_toggled)

func _set_button_action_mode(button: BaseButton):
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS

func _connect_press_button_sound(button: BaseButton):
	button.button_down.connect(_on_any_press_button_pressed)
	button.button_up.connect(_on_any_press_button_released)

func _on_any_toggle_button_toggled(button_pressed):
	if button_pressed:
		button_push_player.play()
	else:
		button_release_player.play()

func _on_any_press_button_pressed():
	button_push_player.play()

func _on_any_press_button_released():
	button_release_player.play()

func _on_non_toggle_button_up(button: Button):
	button.set_pressed_no_signal(false)

func _set_button_pressed_state(button: BaseButton, pressed: bool):
	if button.button_pressed != pressed:
		button.set_pressed_no_signal(pressed)
		if pressed:
			button_push_player.play()
		else:
			button_release_player.play()

func _load_song_metadata():
	bpm = song.bpm
	beat_in_measure = song.beat_in_measure
	var file = FileAccess.open(song.score_json_location, FileAccess.READ)
	if file != null:
		var parsed_metadata = JSON.parse_string(file.get_as_text())
		if parsed_metadata is Dictionary:
			song_metadata = parsed_metadata
			if song_metadata.has("tempo"):
				bpm = float(song_metadata["tempo"])
			var metadata_beats_per_bar = song_metadata.get("beats_per_bar", beat_in_measure)
			if (metadata_beats_per_bar is int or metadata_beats_per_bar is float) and metadata_beats_per_bar > 0 and float(metadata_beats_per_bar) == floor(float(metadata_beats_per_bar)):
				beat_in_measure = int(metadata_beats_per_bar)
			if song_metadata.has("marks"):
				if song_metadata["marks"] is Array:
					song_marks = song_metadata["marks"]
			if song_metadata.has("bars"):
				song_bars = song_metadata["bars"]
				for bar in song_bars:
					if bar is Dictionary:
						if bar.has("x"):
							var bar_x = float(bar["x"])
							if bar_x > score_width:
								score_width = bar_x
			_load_audio_start_position_from_metadata()
	_update_beat_duration()

func _load_audio_start_position_from_metadata():
	if song_metadata.has("audio_start_position"):
		_set_audio_start_position_from_value(song_metadata["audio_start_position"])
	_load_audio_track_start_position_from_metadata("soprano", "soprano_start_position")
	_load_audio_track_start_position_from_metadata("alt", "alt_start_position")
	_load_audio_track_start_position_from_metadata("tenor", "tenor_start_position")
	_load_audio_track_start_position_from_metadata("bass", "bass_start_position")
	_load_audio_track_start_position_from_metadata("backing_track", "backing_track_start_position")
	_load_audio_track_start_position_from_metadata("original_voices", "original_voices_start_position")

func _load_audio_track_start_position_from_metadata(track_name, metadata_key):
	if song_metadata.has(metadata_key):
		audio_track_start_positions[track_name] = _get_audio_start_position_from_value(song_metadata[metadata_key])

func _set_audio_start_position_from_value(value):
	var start_position = _get_audio_start_position_from_value(value)
	audio_start_bar = int(start_position["bar"])
	audio_start_beat = int(start_position["beat"])

func _get_audio_start_position_from_value(value):
	var start_position = {"bar": audio_start_bar, "beat": audio_start_beat}
	if value is Dictionary:
		if value.has("bar"):
			start_position["bar"] = int(value["bar"])
		elif value.has("bar_number"):
			start_position["bar"] = _get_bar_index_for_bar_number(int(value["bar_number"]))
		if value.has("beat"):
			start_position["beat"] = int(value["beat"])
	elif value is String:
		var parts = value.split(":")
		if parts.size() >= 1:
			start_position["bar"] = int(parts[0])
		if parts.size() >= 2:
			start_position["beat"] = int(parts[1])
	return start_position

func _update_beat_duration():
	var speed_factor = speed_factors[speed_variant_index]
	if speed_factor > 0:
		beat_duration = (60.0 / bpm) / speed_factor

func _load_score():
	_sheet_texture_rect.texture = load(song.score_svg_location)
	var file = FileAccess.open(song.score_svg_location, FileAccess.READ)
	if file != null:
		var svg_text = file.get_as_text()
		var view_box_match = RegEx.create_from_string("viewBox=\"([0-9.]+)\\s+([0-9.]+)\\s+([0-9.]+)\\s+([0-9.]+)\"").search(svg_text)
		if view_box_match != null:
			score_width = float(view_box_match.get_string(3))
			score_height = float(view_box_match.get_string(4))

func _update_score_layout():
	if _sheet_texture_rect.texture != null:
		var texture_size = _sheet_texture_rect.texture.get_size()
		score_scale = 1.0
		if texture_size.y > 0:
			score_scale = _sheet_viewport.size.y / texture_size.y
			score_scale = score_scale * zoom_factor
		_sheet_texture_rect.custom_minimum_size = texture_size
		_sheet_texture_rect.size = texture_size
		_sheet_texture_rect.scale = Vector2(score_scale, score_scale)
		_playback_cursor.size.y = texture_size.y * score_scale
		_sheet_texture_rect.position.y = (_sheet_viewport.size.y - (_sheet_texture_rect.size.y * _sheet_texture_rect.scale.y)) / 2.0
		_update_playback_cursor(soprano.get_playback_position())

func _set_from(bar, beat):
	from_bar = bar
	from_beat = beat
	_clamp_from_position()
	_display_from()

func _set_to(bar, beat):
	to_bar = bar
	to_beat = beat
	_clamp_to_position()
	_display_to()

func _display_from():
	var mark_name = _get_mark_name_for_bar_index(from_bar)
	var mark_button_action = _get_mark_button_action_text()
	if mark_name == "":
		button_mark.text = "%02d:%01d\n%s" % [_get_display_bar_number(from_bar), from_beat + 1, mark_button_action]
	else:
		button_mark.text = "%s %02d:%01d\n%s" % [mark_name, _get_display_bar_number(from_bar), from_beat + 1, mark_button_action]

func _get_mark_button_action_text():
	var action_text = "MARK"
	if texture_button_play.button_pressed:
		action_text = "CUE"
	return action_text

func _display_to():
	pass
	#label_to.text = "%02d:%01d" % [to_bar + 1, to_beat]

func _get_beat(_position):
	return _get_total_beat_for_audio_position(_position)
	
func _get_measure(_position):
	return floori(float(_get_beat(_position)) / float(beat_in_measure))

func _get_beat_in_measure(_position):
	return posmod(_get_beat(_position), beat_in_measure)

func _get_position_from_measure(measure):
	return _get_audio_position_from_bar_beat(measure, 0)

func _get_audio_start_total_beat():
	return audio_start_bar * beat_in_measure + audio_start_beat

func _get_audio_start_bar_for_track(track_name):
	var start_bar = audio_start_bar
	if audio_track_start_positions.has(track_name):
		var start_position = audio_track_start_positions[track_name]
		if start_position is Dictionary:
			if start_position.has("bar"):
				start_bar = int(start_position["bar"])
	return start_bar

func _get_audio_start_beat_for_track(track_name):
	var start_beat = audio_start_beat
	if audio_track_start_positions.has(track_name):
		var start_position = audio_track_start_positions[track_name]
		if start_position is Dictionary:
			if start_position.has("beat"):
				start_beat = int(start_position["beat"])
	return start_beat

func _get_audio_start_total_beat_for_track(track_name):
	return _get_audio_start_bar_for_track(track_name) * beat_in_measure + _get_audio_start_beat_for_track(track_name)

func _get_total_beat_for_audio_position(_position):
	return _get_total_beat_for_track_audio_position(_position, "")

func _get_total_beat_for_track_audio_position(_position, track_name):
	var total_beat = _get_audio_start_total_beat()
	if track_name != "":
		total_beat = _get_audio_start_total_beat_for_track(track_name)
	if beat_duration > 0:
		total_beat += floori((_position - song.start_offset) / beat_duration)
	return total_beat

func _get_audio_end_total_beat():
	var total_beat = _get_audio_start_total_beat()
	if soprano.stream != null:
		total_beat = _get_max_audio_end_total_beat_for_track(total_beat, soprano.stream.get_length(), "soprano")
	if alt.stream != null:
		total_beat = _get_max_audio_end_total_beat_for_track(total_beat, alt.stream.get_length(), "alt")
	if tenor.stream != null:
		total_beat = _get_max_audio_end_total_beat_for_track(total_beat, tenor.stream.get_length(), "tenor")
	if bass.stream != null:
		total_beat = _get_max_audio_end_total_beat_for_track(total_beat, bass.stream.get_length(), "bass")
	if backing_track.stream != null:
		total_beat = _get_max_audio_end_total_beat_for_track(total_beat, backing_track.stream.get_length(), "backing_track")
	if original_voices.stream != null:
		total_beat = _get_max_audio_end_total_beat_for_track(total_beat, original_voices.stream.get_length(), "original_voices")
	return total_beat

func _get_max_audio_end_total_beat_for_track(current_total_beat, track_length, track_name):
	var track_end_total_beat = _get_audio_start_total_beat_for_track(track_name)
	if beat_duration > 0:
		track_end_total_beat += int(track_length / beat_duration)
	if track_end_total_beat > current_total_beat:
		return track_end_total_beat
	else:
		return current_total_beat

func _get_audio_position_from_bar_beat(bar, beat):
	return _get_audio_position_from_bar_beat_for_track(bar, beat, "")

func _get_audio_position_from_bar_beat_for_track(bar, beat, track_name):
	var total_beat = bar * beat_in_measure + beat
	return _get_audio_position_from_total_beat_for_track(total_beat, track_name)

func _get_audio_position_from_total_beat_for_track(total_beat, track_name):
	var start_total_beat = _get_audio_start_total_beat()
	if track_name != "":
		start_total_beat = _get_audio_start_total_beat_for_track(track_name)
	var audio_position = (total_beat - start_total_beat) * beat_duration + song.start_offset
	if audio_position < 0.0:
		audio_position = 0.0
	return audio_position

func _play_audio_track_from_bar_beat(player, track_name, bar, beat):
	var total_beat = bar * beat_in_measure + beat
	var start_total_beat = _get_audio_start_total_beat_for_track(track_name)
	if total_beat >= start_total_beat:
		player.play(_get_audio_position_from_total_beat_for_track(total_beat, track_name))
	else:
		player.stop()

func _start_pending_audio_tracks(current_total_beat):
	_start_pending_audio_track(soprano, "soprano", current_total_beat)
	_start_pending_audio_track(alt, "alt", current_total_beat)
	_start_pending_audio_track(tenor, "tenor", current_total_beat)
	_start_pending_audio_track(bass, "bass", current_total_beat)
	_start_pending_audio_track(backing_track, "backing_track", current_total_beat)
	_start_pending_audio_track(original_voices, "original_voices", current_total_beat)

func _start_pending_audio_track(player, track_name, current_total_beat):
	if not player.is_playing():
		var start_total_beat = _get_audio_start_total_beat_for_track(track_name)
		if current_total_beat >= start_total_beat:
			if player.stream != null:
				var playback_position = _get_audio_position_from_total_beat_for_track(current_total_beat, track_name)
				if playback_position < player.stream.get_length():
					player.play(playback_position)

func _process(delta):
	var _position = _get_current_playback_position()
	var cursor_position = _position
	if _is_any_audio_playing():
		var current_total_beat = _get_current_playback_total_beat()
		var current_measure = floori(float(current_total_beat) / float(beat_in_measure))
		texture_button_play.text = "%02d:%01d\nPLAY" % [_get_display_bar_number(current_measure), posmod(current_total_beat, beat_in_measure) + 1]
		cursor_position = (current_total_beat - _get_audio_start_total_beat()) * beat_duration + song.start_offset
		if not is_title_pressed:
			_start_pending_audio_tracks(current_total_beat)
	else:
		texture_button_play.text = "%02d:%01d\nPLAY" % [_get_display_bar_number(from_bar), from_beat + 1]
	if texture_button_play.button_pressed:
		if not _is_any_audio_playing():
			_set_button_pressed_state(texture_button_play, false)
			_display_from()
	if _position == 0:
		cursor_position = _get_audio_position_from_bar_beat(from_bar, from_beat)
	if not is_title_pressed:
		_update_playback_cursor(cursor_position)
	_check_title_pressed()
	_check_scroll_speed()
	_check_mark_button_long_press()

func _on_button_play_toggled(button_pressed):
	if button_pressed:
		if is_title_pressed:
			_stop_intonation()
		_play_audio_track_from_bar_beat(soprano, "soprano", from_bar, from_beat)
		_play_audio_track_from_bar_beat(alt, "alt", from_bar, from_beat)
		_play_audio_track_from_bar_beat(tenor, "tenor", from_bar, from_beat)
		_play_audio_track_from_bar_beat(bass, "bass", from_bar, from_beat)
		_play_audio_track_from_bar_beat(backing_track, "backing_track", from_bar, from_beat)
		_play_audio_track_from_bar_beat(original_voices, "original_voices", from_bar, from_beat)
	else:
		soprano.stop()
		alt.stop()
		tenor.stop()
		bass.stop()
		backing_track.stop()
		original_voices.stop()
	_display_from()

func _on_speed_button_pressed():
	if is_title_pressed:
		_stop_intonation()
	var was_playing = texture_button_play.button_pressed
	var playback_total_beat = _get_audio_start_total_beat()
	if was_playing:
		playback_total_beat = _get_current_playback_total_beat()
		_set_button_pressed_state(texture_button_play, false)
		soprano.stop()
		alt.stop()
		tenor.stop()
		bass.stop()
		backing_track.stop()
		original_voices.stop()
	if speed_variant_index >= speed_variants.size() - 1:
		speed_variant_index = 0
	else:
		speed_variant_index += 1
	_load_audio_streams()
	_update_speed_button_text()
	if was_playing:
		var playback_bar = floori(float(playback_total_beat) / float(beat_in_measure))
		var playback_beat = posmod(playback_total_beat, beat_in_measure)
		_play_audio_track_from_bar_beat(soprano, "soprano", playback_bar, playback_beat)
		_play_audio_track_from_bar_beat(alt, "alt", playback_bar, playback_beat)
		_play_audio_track_from_bar_beat(tenor, "tenor", playback_bar, playback_beat)
		_play_audio_track_from_bar_beat(bass, "bass", playback_bar, playback_beat)
		_play_audio_track_from_bar_beat(backing_track, "backing_track", playback_bar, playback_beat)
		_play_audio_track_from_bar_beat(original_voices, "original_voices", playback_bar, playback_beat)
		_set_button_pressed_state(texture_button_play, true)

func _on_mark_button_down():
	mark_button_press_started_at = Time.get_ticks_msec() / 1000.0
	mark_button_long_press_handled = false

func _on_mark_button_up():
	if mark_button_long_press_handled:
		mark_button_long_press_handled = false
	else:
		_on_mark_button_pressed()

func _check_mark_button_long_press():
	if button_mark.button_pressed:
		if not mark_button_long_press_handled:
			var mark_button_press_duration = (Time.get_ticks_msec() / 1000.0) - mark_button_press_started_at
			if mark_button_press_duration > mark_button_long_press_threshold:
				mark_button_long_press_handled = true
				_reset_to_start_position()

func _reset_to_start_position():
	_set_from(_get_min_bar_index(), 0)
	if not texture_button_play.button_pressed:
		_update_playback_cursor(_get_audio_position_from_bar_beat(from_bar, from_beat))

func _on_mark_button_pressed():
	if texture_button_play.button_pressed:
		if _is_any_audio_playing():
			var current_total_beat = _get_current_playback_total_beat()
			var current_bar = floori(float(current_total_beat) / float(beat_in_measure))
			_set_from(current_bar, 0)
	else:
		if song_marks.is_empty():
			var max_bar = _get_max_bar_index()
			var min_bar = _get_min_bar_index()
			if from_bar == min_bar and from_beat == 0:
				_set_from(max_bar, 0)
			else:
				_set_from(min_bar, 0)
		else:
			_set_from(_get_next_mark_bar_index(), 0)

func _on_volume_changed(button_state, voice):
	voice.set_volume_db([mute, unmute][int(button_state)])

func _apply_volume_button_states():
	_on_volume_changed(check_button_soprano.button_pressed, soprano)
	_on_volume_changed(check_button_alt.button_pressed, alt)
	_on_volume_changed(check_button_tenor.button_pressed, tenor)
	_on_volume_changed(check_button_bass.button_pressed, bass)
	_on_volume_changed(check_button_backing_track.button_pressed, backing_track)
	_on_volume_changed(check_button_original_voices.button_pressed, original_voices)

func _is_any_audio_playing():
	var any_audio_playing = false
	if soprano.is_playing():
		any_audio_playing = true
	elif alt.is_playing():
		any_audio_playing = true
	elif tenor.is_playing():
		any_audio_playing = true
	elif bass.is_playing():
		any_audio_playing = true
	elif backing_track.is_playing():
		any_audio_playing = true
	elif original_voices.is_playing():
		any_audio_playing = true
	return any_audio_playing

func _get_current_playback_position():
	var playback_position = soprano.get_playback_position()
	if soprano.is_playing():
		playback_position = soprano.get_playback_position()
	elif alt.is_playing():
		playback_position = alt.get_playback_position()
	elif tenor.is_playing():
		playback_position = tenor.get_playback_position()
	elif bass.is_playing():
		playback_position = bass.get_playback_position()
	elif backing_track.is_playing():
		playback_position = backing_track.get_playback_position()
	elif original_voices.is_playing():
		playback_position = original_voices.get_playback_position()
	return playback_position

func _get_current_playback_track_name():
	var track_name = ""
	if soprano.is_playing():
		track_name = "soprano"
	elif alt.is_playing():
		track_name = "alt"
	elif tenor.is_playing():
		track_name = "tenor"
	elif bass.is_playing():
		track_name = "bass"
	elif backing_track.is_playing():
		track_name = "backing_track"
	elif original_voices.is_playing():
		track_name = "original_voices"
	return track_name

func _get_current_playback_total_beat():
	return _get_total_beat_for_track_audio_position(_get_current_playback_position(), _get_current_playback_track_name())

func _get_track_name_for_voice(voice):
	var track_name = ""
	if voice == soprano:
		track_name = "soprano"
	elif voice == alt:
		track_name = "alt"
	elif voice == tenor:
		track_name = "tenor"
	elif voice == bass:
		track_name = "bass"
	elif voice == backing_track:
		track_name = "backing_track"
	elif voice == original_voices:
		track_name = "original_voices"
	return track_name

func _get_audio_position_for_voice(bar, beat, voice):
	return _get_audio_position_from_bar_beat_for_track(bar, beat, _get_track_name_for_voice(voice))

func _on_from_to_changed(direction, cmd):
	if direction == "from":
		if cmd == "B+":
			from_bar += 1
		elif cmd == "b+":
			if from_beat >= beat_in_measure - 1:
				from_bar += 1
				from_beat = 0
			else:
				from_beat += 1
		elif cmd == "B-":
			from_bar -= 1
		elif cmd == "b-":
			if from_beat <= 0:
				from_bar -=1
				from_beat = beat_in_measure - 1
			else:
				from_beat -=1
		_clamp_from_position()
		_display_from()
	elif direction == "to":
		if cmd == "B+":
			to_bar += 1
		elif cmd == "b+":
			if to_beat >= beat_in_measure - 1:
				to_bar += 1
				to_beat = 0
			else:
				to_beat += 1
		elif cmd == "B-":
			to_bar -= 1
		elif cmd == "b-":
			if to_beat <= 0:
				to_bar -=1
				to_beat = beat_in_measure - 1
			else:
				to_beat -=1
		_clamp_to_position()
		_display_to()

func _on_title_toggled(button_pressed):
	if button_pressed:
		if not texture_button_play.button_pressed:
			intonation_voices = []
			intonation_voice_index = 0
			intonation_start_bar = from_bar
			intonation_start_beat = from_beat
			intonation_pause_until = 0.0
			if check_button_soprano.button_pressed:
				intonation_voices.append(soprano)
			if check_button_alt.button_pressed:
				intonation_voices.append(alt)
			if check_button_tenor.button_pressed:
				intonation_voices.append(tenor)
			if check_button_bass.button_pressed:
				intonation_voices.append(bass)
			if intonation_voices.is_empty():
				_stop_intonation()
			else:
				is_title_pressed = true
				var current_voice = intonation_voices[intonation_voice_index]
				intonation_start_position = _get_audio_position_for_voice(intonation_start_bar, intonation_start_beat, current_voice)
				intonation_end_position = intonation_start_position + beat_duration
				current_voice.play(intonation_start_position)
				_update_intonation_button_highlight(current_voice)
		else:
			_set_button_pressed_state(button_title, false)
	else:
		_stop_intonation()

func _stop_intonation():
	is_title_pressed = false
	intonation_voices = []
	intonation_voice_index = 0
	intonation_pause_until = 0.0
	soprano.stop()
	alt.stop()
	tenor.stop()
	bass.stop()
	backing_track.stop()
	original_voices.stop()
	_set_button_pressed_state(button_title, false)
	_update_intonation_button_highlight(null)

func _update_intonation_button_highlight(active_voice):
	check_button_soprano.modulate = normal_button_modulate
	check_button_alt.modulate = normal_button_modulate
	check_button_tenor.modulate = normal_button_modulate
	check_button_bass.modulate = normal_button_modulate
	check_button_backing_track.modulate = normal_button_modulate
	check_button_original_voices.modulate = normal_button_modulate
	_reset_voice_button_intonation_style(check_button_soprano)
	_reset_voice_button_intonation_style(check_button_alt)
	_reset_voice_button_intonation_style(check_button_tenor)
	_reset_voice_button_intonation_style(check_button_bass)
	if active_voice == soprano:
		_apply_voice_button_intonation_style(check_button_soprano)
	elif active_voice == alt:
		_apply_voice_button_intonation_style(check_button_alt)
	elif active_voice == tenor:
		_apply_voice_button_intonation_style(check_button_tenor)
	elif active_voice == bass:
		_apply_voice_button_intonation_style(check_button_bass)

func _reset_voice_button_intonation_style(button: Button):
	button.add_theme_stylebox_override("normal", voice_button_normal_style)
	button.add_theme_stylebox_override("hover", voice_button_hover_style)
	button.add_theme_stylebox_override("pressed", voice_button_pressed_style)
	button.add_theme_color_override("font_color", voice_button_font_color)
	button.add_theme_color_override("font_hover_color", voice_button_font_hover_color)
	button.add_theme_color_override("font_pressed_color", voice_button_font_pressed_color)

func _apply_voice_button_intonation_style(button: Button):
	button.add_theme_stylebox_override("normal", button_title.get_theme_stylebox("normal"))
	button.add_theme_stylebox_override("hover", button_title.get_theme_stylebox("hover"))
	button.add_theme_stylebox_override("pressed", button_title.get_theme_stylebox("pressed"))
	button.add_theme_color_override("font_color", button_title.get_theme_color("font_color"))
	button.add_theme_color_override("font_hover_color", button_title.get_theme_color("font_hover_color"))
	button.add_theme_color_override("font_pressed_color", button_title.get_theme_color("font_pressed_color"))

func _check_title_pressed():
	if is_title_pressed:
		if intonation_pause_until > 0.0:
			if Time.get_ticks_msec() / 1000.0 >= intonation_pause_until:
				intonation_pause_until = 0.0
				if intonation_voice_index < intonation_voices.size():
					var paused_voice = intonation_voices[intonation_voice_index]
					intonation_start_position = _get_audio_position_for_voice(intonation_start_bar, intonation_start_beat, paused_voice)
					intonation_end_position = intonation_start_position + beat_duration
					paused_voice.play(intonation_start_position)
					_update_intonation_button_highlight(paused_voice)
				else:
					_stop_intonation()
		elif intonation_voice_index < intonation_voices.size():
			var current_voice = intonation_voices[intonation_voice_index]
			if not current_voice.is_playing() or current_voice.get_playback_position() >= intonation_end_position:
				current_voice.stop()
				intonation_voice_index += 1
				intonation_pause_until = Time.get_ticks_msec() / 1000.0 + beat_duration
				_update_intonation_button_highlight(current_voice)
		else:
			_stop_intonation()


func _on_sheet_texture_rect_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				current_location = event.position.x
				scroll_speed = 0
				tap_start_position = event.position
			else:
				if tap_start_position.distance_to(event.position) <= tap_drag_threshold:
					if event.position.y < _sheet_viewport.size.y / 2.0:
						if event.position.x >= _sheet_viewport.size.x / 2.0:
							_on_from_to_changed("from", "B+")
						else:
							_on_from_to_changed("from", "B-")
					else:
						if event.position.x >= _sheet_viewport.size.x / 2.0:
							_on_from_to_changed("from", "b+")
						else:
							_on_from_to_changed("from", "b-")
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_set_zoom(zoom_factor + zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_set_zoom(zoom_factor - zoom_step)
	if event is InputEventMouseMotion and event.button_mask == 1:
		if event.position.x > current_location:
			if event.position.x - current_location > 50:
				if event.position.y >= int(get_viewport().get_visible_rect().size.y / 2):
					_on_from_to_changed("from", "b+")
				else:
					_on_from_to_changed("from", "B+")
				current_location = event.position.x
		elif current_location > event.position.x:
			if current_location - event.position.x > 50:
				if event.position.y >= int(get_viewport().get_visible_rect().size.y / 2):
					_on_from_to_changed("from", "b-")
				else:
					_on_from_to_changed("from", "B-")
				current_location = event.position.x
				
		if abs(event.relative.x) > 300:
			scroll_speed = event.relative.x
			scroll_is_bar_mode = event.position.y < int(get_viewport().get_visible_rect().size.y / 2)
	if event is InputEventScreenTouch:
		if event.pressed:
			active_touches[event.index] = event.position
			if active_touches.size() == 2:
				var touch_positions = active_touches.values()
				pinch_distance = touch_positions[0].distance_to(touch_positions[1])
		else:
			active_touches.erase(event.index)
			if active_touches.size() < 2:
				pinch_distance = 0.0
	if event is InputEventScreenDrag:
		active_touches[event.index] = event.position
		if active_touches.size() == 2:
			var touch_positions = active_touches.values()
			var new_pinch_distance = touch_positions[0].distance_to(touch_positions[1])
			if pinch_distance > 0.0 and new_pinch_distance > 0.0:
				var zoom_ratio = new_pinch_distance / pinch_distance
				_set_zoom(zoom_factor * zoom_ratio)
			pinch_distance = new_pinch_distance
		
#		print(event)
#		if event.button_index == MOUSE_BUTTON_LEFT:
#			print(event.position)
#		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not swipe_in_progress:
#			swipe_start_position = event.position.x
#			swipe_in_progress = true
	
#	if event is InputEventMouseButton:
#		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and swipe_in_progress:
#			if abs(swipe_start_position - event.position.x) > swipe_sensitivity:
#				if swipe_start_position - event.position.x > 0:
#					print(event.position.x)
#					_on_swipe_left()
#					pass
#				if swipe_start_position - event.position.x < 0:
#					_on_swipe_right()
#					pass
#			swipe_in_progress = false

func _check_scroll_speed():
	if scroll_speed > 0:
		scroll_speed -= 1
		_on_from_to_changed("from", "B+" if scroll_is_bar_mode else "b+")
	if scroll_speed < 0:
		scroll_speed += 1
		_on_from_to_changed("from", "B-" if scroll_is_bar_mode else "b-")

func _set_zoom(value):
	if value < min_zoom_factor:
		zoom_factor = min_zoom_factor
	elif value > max_zoom_factor:
		zoom_factor = max_zoom_factor
	else:
		zoom_factor = value
	pan_measure_index = -1
	_update_score_layout()

func _clamp_from_position():
	if from_beat < 0:
		from_beat = 0
	if from_beat >= beat_in_measure:
		from_beat = beat_in_measure - 1
	var min_bar = _get_min_bar_index()
	if from_bar < min_bar:
		from_bar = min_bar
		from_beat = 0
	var max_bar = _get_max_bar_index()
	if from_bar > max_bar:
		from_bar = max_bar

func _clamp_to_position():
	if to_beat < 0:
		to_beat = 0
	if to_beat >= beat_in_measure:
		to_beat = beat_in_measure - 1
	var min_bar = _get_min_bar_index()
	if to_bar < min_bar:
		to_bar = min_bar
		to_beat = 0
	var max_bar = _get_max_bar_index()
	if to_bar > max_bar:
		to_bar = max_bar

func _get_min_bar_index():
	var min_bar = 0
	if audio_start_bar < min_bar:
		min_bar = audio_start_bar
	if _get_audio_start_bar_for_track("soprano") < min_bar:
		min_bar = _get_audio_start_bar_for_track("soprano")
	if _get_audio_start_bar_for_track("alt") < min_bar:
		min_bar = _get_audio_start_bar_for_track("alt")
	if _get_audio_start_bar_for_track("tenor") < min_bar:
		min_bar = _get_audio_start_bar_for_track("tenor")
	if _get_audio_start_bar_for_track("bass") < min_bar:
		min_bar = _get_audio_start_bar_for_track("bass")
	if _get_audio_start_bar_for_track("backing_track") < min_bar:
		min_bar = _get_audio_start_bar_for_track("backing_track")
	if _get_audio_start_bar_for_track("original_voices") < min_bar:
		min_bar = _get_audio_start_bar_for_track("original_voices")
	return min_bar

func _get_max_bar_index():
	var audio_max_bar = floori(float(max_beat) / float(beat_in_measure))
	if song_bars.is_empty():
		return audio_max_bar
	else:
		var sheet_max_bar = song_bars.size() - 1
		if audio_max_bar > sheet_max_bar:
			return audio_max_bar
		else:
			return sheet_max_bar

func _get_display_bar_number(bar_index):
	if song_bars.is_empty():
		if bar_index < 0:
			return bar_index
		else:
			return bar_index + 1
	else:
		if bar_index < 0:
			return bar_index
		if bar_index >= song_bars.size():
			var last_bar_index = song_bars.size() - 1
			var last_bar_number = last_bar_index + 1
			var last_bar = song_bars[last_bar_index]
			if last_bar is Dictionary:
				if last_bar.has("bar_number"):
					last_bar_number = int(last_bar["bar_number"])
			return last_bar_number + (bar_index - last_bar_index)
		else:
			var current_bar = song_bars[bar_index]
			if current_bar is Dictionary:
				if current_bar.has("bar_number"):
					return int(current_bar["bar_number"])
			return bar_index + 1

func _get_bar_index_for_bar_number(bar_number):
	var bar_index = int(bar_number) - 1
	if int(bar_number) <= 0:
		bar_index = int(bar_number)
	elif not song_bars.is_empty():
		for index in range(song_bars.size()):
			var bar = song_bars[index]
			if bar is Dictionary:
				if bar.has("bar_number"):
					if int(bar["bar_number"]) == int(bar_number):
						bar_index = index
	return bar_index

func _get_mark_name_for_bar_index(bar_index):
	var mark_name = ""
	var bar_number = _get_display_bar_number(bar_index)
	for mark in song_marks:
		if mark is Dictionary:
			if mark.has("bar_number"):
				if int(mark["bar_number"]) == bar_number:
					if mark.has("name"):
						mark_name = str(mark["name"])
	return mark_name

func _get_next_mark_bar_index():
	var next_mark_bar_index = -1
	var first_mark_bar_index = _get_min_bar_index()
	if first_mark_bar_index > from_bar:
		next_mark_bar_index = first_mark_bar_index
	if 0 > from_bar:
		if next_mark_bar_index < 0 or 0 < next_mark_bar_index:
			next_mark_bar_index = 0
	for mark in song_marks:
		if mark is Dictionary:
			if mark.has("bar_number"):
				var mark_bar_number = int(mark["bar_number"])
				var mark_bar_index = _get_bar_index_for_bar_number(mark_bar_number)
				if first_mark_bar_index < 0 or mark_bar_index < first_mark_bar_index:
					first_mark_bar_index = mark_bar_index
				if mark_bar_index > from_bar:
					if next_mark_bar_index < 0 or mark_bar_index < next_mark_bar_index:
						next_mark_bar_index = mark_bar_index
	var last_bar_index = _get_max_bar_index()
	if first_mark_bar_index < 0 or last_bar_index < first_mark_bar_index:
		first_mark_bar_index = last_bar_index
	if last_bar_index > from_bar:
		if next_mark_bar_index < 0 or last_bar_index < next_mark_bar_index:
			next_mark_bar_index = last_bar_index
	if next_mark_bar_index < 0:
		next_mark_bar_index = first_mark_bar_index
	return next_mark_bar_index

func _update_playback_cursor(_position):
	if song_bars.is_empty():
		_playback_cursor.visible = false
	else:
		_playback_cursor.visible = true
		var current_bar_index = _get_measure(_position)
		if current_bar_index < 0:
			current_bar_index = 0
		if current_bar_index >= song_bars.size():
			current_bar_index = song_bars.size() - 1
		var current_bar = song_bars[current_bar_index]
		if current_bar is Dictionary:
			if current_bar.has("x"):
				if pan_measure_index != current_bar_index:
					pan_measure_index = current_bar_index
					pan_start_offset_x = score_offset_x
				var cursor_x = float(current_bar["x"])
				var next_cursor_x = cursor_x
				if current_bar_index + 1 < song_bars.size():
					var next_bar = song_bars[current_bar_index + 1]
					if next_bar is Dictionary:
						next_cursor_x = float(next_bar.get("x", cursor_x))
				else:
					next_cursor_x = float(song_metadata.get("score_end_x", cursor_x))
				var measure_duration = beat_in_measure * beat_duration
				var measure_progress = 0.0
				if measure_duration > 0:
					var measure_start = current_bar_index * measure_duration
					measure_progress = (_position - measure_start) / measure_duration
					if measure_progress < 0.0:
						measure_progress = 0.0
					if measure_progress > 1.0:
						measure_progress = 1.0
				var interpolated_cursor_x = lerpf(cursor_x, next_cursor_x, measure_progress)
				var mapped_cursor_x = interpolated_cursor_x
				var mapped_current_cursor_x = cursor_x
				var mapped_next_cursor_x = next_cursor_x
				if score_width > 0:
					mapped_cursor_x = (interpolated_cursor_x / score_width) * (_sheet_texture_rect.size.x * _sheet_texture_rect.scale.x)
					mapped_current_cursor_x = (cursor_x / score_width) * (_sheet_texture_rect.size.x * _sheet_texture_rect.scale.x)
					mapped_next_cursor_x = (next_cursor_x / score_width) * (_sheet_texture_rect.size.x * _sheet_texture_rect.scale.x)
				var viewport_width = _get_sheet_viewport_width()
				var sheet_width = _sheet_texture_rect.size.x * _sheet_texture_rect.scale.x
				var desired_offset_x = 0.0
				if sheet_width > viewport_width:
					var target_bar_screen_x = _get_sheet_target_x(viewport_width)
					var next_bar_offset_x = target_bar_screen_x - mapped_next_cursor_x
					var current_bar_offset_x = score_offset_x
					var min_offset_x = viewport_width - sheet_width
					if current_bar_offset_x < min_offset_x:
						current_bar_offset_x = min_offset_x
					if current_bar_offset_x > 0:
						current_bar_offset_x = 0
					if next_bar_offset_x < min_offset_x:
						next_bar_offset_x = min_offset_x
					if next_bar_offset_x > 0:
						next_bar_offset_x = 0
					var current_bar_screen_x = mapped_current_cursor_x + current_bar_offset_x
					var next_bar_screen_x = mapped_next_cursor_x + current_bar_offset_x
					var jump_offset_x = target_bar_screen_x - mapped_current_cursor_x
					if jump_offset_x < min_offset_x:
						jump_offset_x = min_offset_x
					if jump_offset_x > 0:
						jump_offset_x = 0
					if current_bar_screen_x < 0 or current_bar_screen_x > viewport_width:
						desired_offset_x = jump_offset_x
					elif next_bar_screen_x > viewport_width or next_bar_screen_x < 0:
						desired_offset_x = jump_offset_x
					else:
						desired_offset_x = current_bar_offset_x
				else:
					desired_offset_x = 0
				score_offset_x = desired_offset_x
				_sheet_texture_rect.position.x = score_offset_x
				_sheet_texture_rect.position.y = (_sheet_viewport.size.y - (_sheet_texture_rect.size.y * _sheet_texture_rect.scale.y)) / 2.0
				var cursor_position_x = mapped_cursor_x + score_offset_x
				if cursor_position_x < 0:
					cursor_position_x = 0
				if cursor_position_x > viewport_width - _playback_cursor.size.x:
					cursor_position_x = viewport_width - _playback_cursor.size.x
				_playback_cursor.position.x = cursor_position_x
				_playback_cursor.position.y = _sheet_texture_rect.position.y

func _get_sheet_viewport_width():
	return _sheet_viewport.size.x

func _get_sheet_target_x(viewport_width):
	return viewport_width * 0.15
	
