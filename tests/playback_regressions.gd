extends SceneTree

class MetadataSong:
	extends RefCounted
	var bpm = 144.0
	var beat_in_measure = 4
	var score_json_location: String

var failures = 0

func _initialize():
	call_deferred("run_checks")

func check(condition: bool, message: String):
	if not condition:
		failures += 1
		push_error(message)

func run_checks():
	var main = load("res://source/view/main/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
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
	await create_timer(0.2).timeout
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

	var fixture_path = "user://metadata_regression_%s.json" % Time.get_ticks_usec()
	var file = FileAccess.open(fixture_path, FileAccess.WRITE)
	if file == null:
		check(false, "Could not create metadata fixture")
	else:
		file.store_string(JSON.stringify({
			"tempo": 120,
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
		check(main.audio_start_bar == 1, "Global bar-number offsets must use the loaded bar mapping")
		check(main.audio_start_beat == 2, "Global beat offset should be preserved")
		check(main._get_audio_start_bar_for_track("soprano") == 1, "Track offsets must use the loaded bar mapping")
		check(main._get_audio_start_beat_for_track("soprano") == 1, "Track beat offset should be preserved")
		check(main._get_audio_start_bar_for_track("alt") == 3, "Legacy string offsets should still work")
		check(main._get_audio_start_bar_for_track("tenor") == 4, "Zero-based object offsets should still work")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path))

	main.queue_free()
	# Allow the audio mixer to release stopped playbacks before shutdown.
	await create_timer(0.2).timeout
	print("Playback regression checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)
