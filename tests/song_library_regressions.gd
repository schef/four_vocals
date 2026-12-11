extends SceneTree

var failures = 0
var created_files: Array[String] = []
var fixture_path = ""

func _initialize():
	call_deferred("run_checks")

func check(condition: bool, message: String):
	if not condition:
		failures += 1
		push_error(message)

func write_package(path: String, manifest: Dictionary, extra_path = ""):
	var archive = ZIPPacker.new()
	check(archive.open(path) == OK, "Fixture archive should open")
	archive.start_file("manifest.json")
	archive.write_file(JSON.stringify(manifest).to_utf8_buffer())
	archive.close_file()
	archive.start_file("score.svg")
	archive.write_file('<svg xmlns="http://www.w3.org/2000/svg" width="200" height="100" viewBox="0 0 200 100"><path d="M0 50h200" stroke="black"/></svg>'.to_utf8_buffer())
	archive.close_file()
	archive.start_file("audio/lead.ogg")
	archive.write_file(FileAccess.get_file_as_bytes("res://songs/001/soprano.ogg"))
	archive.close_file()
	if extra_path != "":
		archive.start_file(extra_path)
		archive.write_file("unsafe".to_utf8_buffer())
		archive.close_file()
	archive.close()

func run_checks():
	var library = root.get_node("SongLibrary")
	var bundled = FvSong.new()
	var error = bundled.open(library.BUNDLED_SONG)
	check(error == "", "Bundled package should load: " + error)
	if error != "":
		quit(1)
		return
	check(bundled.manifest.tracks.size() == 6, "Bundled package should have six tracks")
	check(bundled.speeds() == [1.0, 0.8, 0.6], "Bundled package should expose all three speeds")
	var duplicate = library.import_song(library.BUNDLED_SONG)
	check(duplicate.error == "" and duplicate.existing, "Importing the bundled package should not duplicate it")

	change_scene_to_file("res://source/view/menu/menu.tscn")
	await scene_changed
	var menu = current_scene
	check(menu.songs.size() >= 1, "Startup menu should list the bundled song")
	menu._refresh(library.BUNDLED_SONG)
	await menu._open_selected()
	await scene_changed
	var player = current_scene
	check(player is Main and player.package != null, "Open song should enter the package player")
	check(player.tracks.size() == 6 and player.song_bars.size() == 70, "Player should read package metadata")
	check(player.tracks.backing_track.button.button_pressed, "Backing track should be enabled by default")
	check(is_equal_approx(player.tracks.backing_track.player.volume_db, player.unmute), "Backing track should start unmuted")
	check(not player.tracks.original_voices.button.button_pressed, "Reference voices should remain off by default")
	player.texture_button_play.button_pressed = true
	check(player._is_any_audio_playing(), "Package audio should play")
	player._on_speed_button_pressed()
	check(player.speed_factors[player.speed_variant_index] == 0.8, "Speed button should switch package variants")
	player._return_to_library()
	await scene_changed
	check(current_scene.has_node("ImportDialog"), "Back button should return to the library")
	check(library.selected_song == null, "Returning to the library should release the selected package")

	fixture_path = "user://song_import_test_%s.fvsong" % Time.get_ticks_usec()
	created_files.append(fixture_path)
	var manifest = {
		"format": "four-vocals-song", "version": 1,
		"title": "Import regression " + str(Time.get_ticks_usec()),
		"timing": {"bpm": 120, "beats_per_bar": 3},
		"score": {"file": "score.svg", "layout": "horizontal", "bars": [{"bar_number": 1, "x": 0}], "score_end_x": 200},
		"tracks": [{"id": "lead", "name": "Lead voice", "role": "vocal", "variants": [{"speed": 1.0, "file": "audio/lead.ogg"}]}],
	}
	write_package(fixture_path, manifest)
	var expected_path = library.LIBRARY_DIRECTORY.path_join(FileAccess.get_sha256(fixture_path) + ".fvsong")
	created_files.append(expected_path)
	menu = current_scene
	await menu._import_song(fixture_path)
	check(FileAccess.file_exists(expected_path), "Import should persist a package in user storage")
	var imported_again = library.import_song(fixture_path)
	check(imported_again.error == "" and imported_again.existing, "Importing identical bytes should reuse the library entry")
	var fresh_library = load("res://songs/song_library.gd").new()
	var found = false
	for entry in fresh_library.entries():
		found = found or entry.path == expected_path
	check(found, "A fresh library instance should rediscover imported songs")
	fresh_library.free()
	await menu._open_selected()
	await scene_changed
	player = current_scene
	check(player.tracks.has("lead") and player.tracks.size() == 1, "Player should support custom track IDs and optional tracks")
	check(player.button_speed.disabled, "One-speed songs should disable the speed button")
	check(player.beat_in_measure == 3, "Imported meter should reach the player")
	player.texture_button_play.button_pressed = true
	check(player.tracks.lead.player.is_playing(), "Custom imported track should play")
	player.texture_button_play.button_pressed = false
	player.button_title.button_pressed = true
	check(player.intonation_voices.size() == 1, "Custom vocal tracks should participate in intonation")
	player._return_to_library()
	await scene_changed

	manifest.version = 2
	write_package(fixture_path, manifest)
	var rejected = library.import_song(fixture_path)
	check(rejected.error != "", "Unsupported format versions should be rejected")
	manifest.version = 1
	manifest.offset_seconds = 1
	write_package(fixture_path, manifest)
	rejected = library.import_song(fixture_path)
	check(rejected.error != "", "Audio offsets should be rejected rather than silently ignored")
	manifest.erase("offset_seconds")
	write_package(fixture_path, manifest, "score.svg")
	rejected = library.import_song(fixture_path)
	check(rejected.error != "", "Duplicate ZIP member names should be rejected")
	write_package(fixture_path, manifest, "../escape.txt")
	rejected = library.import_song(fixture_path)
	check(rejected.error != "", "Unsafe ZIP paths should be rejected")
	manifest.tracks[0].variants[0].file = "missing.ogg"
	write_package(fixture_path, manifest)
	rejected = library.import_song(fixture_path)
	check(rejected.error != "", "Missing audio assets should be rejected")
	for path in created_files:
		DirAccess.remove_absolute(path)
	current_scene.queue_free()
	await create_timer(0.3).timeout
	print("Song library regression checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)
