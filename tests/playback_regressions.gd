extends SceneTree

class CursorClockPlayer:
	extends "res://source/view/main/main.gd"
	var simulate_clock = false
	var simulated_position = 0.0
	var cursor_audio_position = 0.0

	func _get_current_playback_position():
		return simulated_position if simulate_clock else super._get_current_playback_position()

	func _is_any_audio_playing():
		return simulate_clock or super._is_any_audio_playing()

	func _get_current_playback_track_name():
		return "soprano" if simulate_clock else super._get_current_playback_track_name()

	func _start_pending_audio_tracks(current_total_beat):
		if not simulate_clock:
			super._start_pending_audio_tracks(current_total_beat)

	func _update_playback_cursor(position):
		cursor_audio_position = position
		super._update_playback_cursor(position)

class MetadataSong:
	extends RefCounted
	var bpm = 144.0
	var beat_in_measure = 4
	var start_offset = 0.0
	var score_json_location: String

var failures = 0

func _initialize():
	call_deferred("run_checks")

func check(condition: bool, message: String):
	if not condition:
		failures += 1
		push_error(message)

func tap_button(button: Button):
	for pressed in [true, false]:
		var touch = InputEventScreenTouch.new()
		touch.index = 0
		touch.position = button.get_global_rect().get_center()
		touch.pressed = pressed
		root.push_input(touch, true)

func sheet_touch(main, index: int, position: Vector2, pressed: bool, canceled = false):
	var touch = InputEventScreenTouch.new()
	touch.index = index
	touch.position = position
	touch.pressed = pressed
	touch.canceled = canceled
	main._on_sheet_texture_rect_gui_input(touch)

func run_checks():
	var main = load("res://source/view/main/main.tscn").instantiate()
	main.set_script(CursorClockPlayer)
	root.add_child(main)
	await process_frame
	main.set_process(false)
	check(not Input.emulate_mouse_from_touch, "Native touch must not also generate mouse clicks")
	var toggles = [0]
	main.texture_button_play.toggled.connect(func(_pressed): toggles[0] += 1)
	tap_button(main.texture_button_play)
	check(toggles[0] == 1 and main.texture_button_play.button_pressed, "One native touch should start playback exactly once")
	check(main._is_any_audio_playing(), "Native touch should leave audio playing")
	tap_button(main.texture_button_play)
	check(toggles[0] == 2 and not main.texture_button_play.button_pressed, "A second native touch should stop playback exactly once")
	var upper_right = main._sheet_viewport.size * Vector2(0.75, 0.25)
	sheet_touch(main, 0, upper_right, true)
	sheet_touch(main, 0, upper_right, false)
	check(main.from_bar == 1, "A single-finger score tap should advance one bar")
	var lower_right = main._sheet_viewport.size * Vector2(0.75, 0.75)
	sheet_touch(main, 0, lower_right, true)
	sheet_touch(main, 0, lower_right, false)
	check(main.from_bar == 1 and main.from_beat == 1, "A lower-half touch should advance one beat")
	sheet_touch(main, 0, upper_right, true)
	sheet_touch(main, 0, upper_right, false, true)
	check(main.from_bar == 1, "Canceled touches must not navigate")
	var old_zoom = main.zoom_factor
	sheet_touch(main, 0, Vector2(100, 100), true)
	sheet_touch(main, 1, Vector2(200, 100), true)
	var pinch = InputEventScreenDrag.new()
	pinch.index = 1
	pinch.position = Vector2(250, 100)
	pinch.relative = Vector2(50, 0)
	main._on_sheet_texture_rect_gui_input(pinch)
	sheet_touch(main, 1, pinch.position, false)
	sheet_touch(main, 0, Vector2(100, 100), false)
	check(main.zoom_factor > old_zoom, "Pinch zoom should work without mouse emulation")
	check(main.from_bar == 1 and main.from_beat == 1, "Pinch gestures must not produce stray navigation taps")
	main._set_zoom(old_zoom)
	main._set_from(0, 0)
	# Exercise the frame update, not just the cursor's interpolation helper.
	# Snowfall's 80 BPM at all four speeds must retain fractional beats.
	var original_beat_duration = main.beat_duration
	main.simulate_clock = true
	for speed in [1.2, 1.0, 0.8, 0.6]:
		main.beat_duration = 0.75 / speed
		for beat_fraction in [0.1, 0.5, 0.9, 1.25, 3.9, 4.1]:
			main.simulated_position = beat_fraction * main.beat_duration
			main._process(1.0 / 30.0)
			check(is_equal_approx(main.cursor_audio_position, main.simulated_position), "Frame cursor must retain fractional audio time at speed %s, beat %s" % [speed, beat_fraction])
	main.audio_track_start_positions = {"soprano": {"bar": 1, "beat": 0}}
	main.simulated_position = main.beat_duration * 0.5
	main._process(1.0 / 30.0)
	check(is_equal_approx(main.cursor_audio_position, main.beat_duration * 4.5), "Fractional cursor time must preserve legacy track start positions")
	main.audio_track_start_positions = {}
	main.simulate_clock = false
	main.beat_duration = original_beat_duration
	check(main.speed_gauge.max_speed_percent == 100.0, "The gauge should be full at normal speed")
	main.speed_variants = ["100", "120", "80", "60"]
	main.speed_variant_index = 1
	main._update_speed_button_text()
	check(main.speed_gauge.arc_color == SpeedGauge.FAST_COLOR, "120% gauge should be red")
	check(main.speed_gauge.speed_percent >= main.speed_gauge.max_speed_percent, "120% should saturate the normal gauge range")
	check(main.speed_value_label.get_theme_color("font_color") == SpeedGauge.FAST_COLOR, "120% label should be red")
	main.speed_variant_index = 0
	main._update_speed_button_text()
	check(main.speed_gauge.arc_color == SpeedGauge.NORMAL_COLOR, "100% gauge should return to blue")
	check(main.speed_gauge.speed_percent == main.speed_gauge.max_speed_percent, "100% should fill the gauge")
	check(not main.speed_value_label.has_theme_color_override("font_color"), "Normal speed should restore the label's theme color")
	main.speed_variants = ["100", "80", "60"]
	main.check_button_soprano.set_pressed_no_signal(true)
	main.check_button_alt.set_pressed_no_signal(false)
	main.check_button_tenor.set_pressed_no_signal(false)
	main.check_button_bass.set_pressed_no_signal(false)

	main.button_title.button_pressed = true
	check(main.is_title_pressed, "Intonation should start with a selected voice")
	main.texture_button_play.button_pressed = true
	check(not main.is_title_pressed, "Play should end intonation")
	check(not main.button_title.button_pressed, "Play should release the intonation button")
	main._check_title_pressed()
	check(main.soprano.is_playing(), "Intonation cleanup must not interrupt normal playback")
	main.texture_button_play.button_pressed = false

	main.button_title.button_pressed = true
	main._on_speed_button_pressed()
	check(not main.is_title_pressed, "Speed changes should end the old-speed preview")
	check(not main._is_any_audio_playing(), "Speed changes should leave preview audio stopped")

	var short_stream = AudioStreamWAV.new()
	short_stream.mix_rate = 8000
	var samples = PackedByteArray()
	samples.resize(400)
	short_stream.data = samples
	main.soprano.stream = short_stream
	main.button_title.button_pressed = true
	var audio_deadline = Time.get_ticks_msec() + 2000
	while main.soprano.is_playing() and Time.get_ticks_msec() < audio_deadline:
		await create_timer(0.05).timeout
	check(not main.soprano.is_playing(), "Short preview should have finished naturally")
	main._check_title_pressed()
	check(main.intonation_voice_index == 1, "A naturally completed preview should advance")
	check(not main.soprano.is_playing(), "A naturally completed preview must not restart")
	main.intonation_pause_until = 0.001
	main._check_title_pressed()
	check(not main.is_title_pressed, "Intonation should finish after the final voice")

	# A full-length preview still stops at the requested one-beat boundary.
	samples.resize(16000)
	short_stream.data = samples
	main.button_title.button_pressed = true
	main.intonation_end_position = 0.0
	main._check_title_pressed()
	check(main.intonation_voice_index == 1, "A playing preview should advance at its end boundary")
	check(not main.soprano.is_playing(), "The preview should stop at its end boundary")
	main._stop_intonation()

	# The shared endpoint supplies the final bar's end without another bar entry.
	main.song_bars = [{"bar_number": 1, "x": 10.0}]
	main.song_metadata = {"score_end_x": 20.0}
	main.score_width = 100.0
	main._sheet_viewport.size = Vector2(1920, 600)
	main._sheet_texture_rect.custom_minimum_size = Vector2.ZERO
	main._sheet_texture_rect.size = Vector2(1000, 100)
	main._sheet_texture_rect.scale = Vector2.ONE
	var measure_duration = main.beat_in_measure * main.beat_duration
	main._update_playback_cursor(measure_duration * 0.5)
	check(is_equal_approx(main._playback_cursor.position.x, 150.0), "Final-bar cursor should interpolate toward score_end_x")
	main._update_playback_cursor(measure_duration * 2.0)
	check(is_equal_approx(main._playback_cursor.position.x, 200.0), "Cursor should stay at the final endpoint after the score ends")
	main.song_bars = [{"bar_number": 1, "x": 10.0}, {"bar_number": 2, "x": 20.0}]
	main.song_metadata = {"score_end_x": 40.0}
	main._update_playback_cursor(measure_duration * 0.5)
	check(is_equal_approx(main._playback_cursor.position.x, 150.0), "Earlier bars should end at the next bar, not score_end_x")
	main.song_metadata = {}
	main._update_playback_cursor(measure_duration * 0.5)
	check(is_equal_approx(main._playback_cursor.position.x, 150.0), "Legacy x-only metadata should still interpolate")
	main._update_playback_cursor(measure_duration * 1.5)
	check(is_equal_approx(main._playback_cursor.position.x, 200.0), "Legacy metadata without score_end_x should retain its final cursor position")

	var fixture_path = "user://metadata_regression_%s.json" % Time.get_ticks_usec()
	var file = FileAccess.open(fixture_path, FileAccess.WRITE)
	if file == null:
		check(false, "Could not create metadata fixture")
	else:
		file.store_string(JSON.stringify({
			"tempo": 120,
			"beats_per_bar": 3,
			"bars": [{"bar_number": 0, "x": 0}, {"bar_number": 10, "x": 100}],
			"audio_start_position": {"bar_number": 10, "beat": 2},
			"soprano_start_position": {"bar_number": 10, "beat": 1},
			"alt_start_position": "3:2",
			"tenor_start_position": {"bar": 4, "beat": 3},
		}))
		file.close()
		var fixture_song = MetadataSong.new()
		fixture_song.score_json_location = fixture_path
		main.song = fixture_song
		main.song_bars = []
		main._load_song_metadata()
		check(main.beat_in_measure == 3, "Song metadata should override the default meter")
		check(is_equal_approx(main._get_audio_position_from_bar_beat(2, 0), main.beat_duration), "Seeking should use the metadata meter and audio offset")
		check(main.audio_start_bar == 1, "Global bar-number offsets must use the loaded bar mapping")
		check(main.audio_start_beat == 2, "Global beat offset should be preserved")
		check(main._get_audio_start_bar_for_track("soprano") == 1, "Track offsets must use the loaded bar mapping")
		check(main._get_audio_start_beat_for_track("soprano") == 1, "Track beat offset should be preserved")
		check(main._get_audio_start_bar_for_track("alt") == 3, "Legacy string offsets should still work")
		check(main._get_audio_start_bar_for_track("tenor") == 4, "Zero-based object offsets should still work")
		for meter in [null, 0, -1, 2.5, "invalid"]:
			var metadata = {"tempo": 120}
			if meter != null:
				metadata["beats_per_bar"] = meter
			file = FileAccess.open(fixture_path, FileAccess.WRITE)
			file.store_string(JSON.stringify(metadata))
			file.close()
			main._load_song_metadata()
			check(main.beat_in_measure == 4, "Missing or invalid meter should retain the legacy default")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path))

	main.queue_free()
	# Allow the audio mixer to release stopped playbacks before shutdown.
	await create_timer(0.2).timeout
	print("Playback regression checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)
