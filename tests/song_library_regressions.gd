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

func tap_song_card(path: String):
	var menu = current_scene
	for index in range(menu.songs.size()):
		if menu.songs[index].path == path:
			var button = menu.song_list.get_child(index)
			button.button_down.emit()
			button.button_up.emit()
			button.pressed.emit()
			return
	check(false, "Song card not found: " + path)
	quit(1)

func hold_song_card(path: String):
	var menu = current_scene
	for index in range(menu.songs.size()):
		if menu.songs[index].path == path:
			var button = menu.song_list.get_child(index)
			button.button_down.emit()
			await create_timer(0.7).timeout
			check(menu.delete_button.visible, "A long press should reveal Delete song")
			check(button.get_theme_stylebox("normal") == menu.delete_style, "A long-pressed song card should turn red")
			button.button_up.emit()
			button.pressed.emit()
			await process_frame
			check(current_scene == menu, "Releasing a long press must not open the song")
			return
	check(false, "Song card not found for long press: " + path)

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
	var previous_storage = library.storage_directory
	var previous_settings = library.settings_path
	var previous_theme = library.screen_theme_index
	var previous_cache_directory = library.package_cache_directory
	var previous_cached_paths = library._bundled_cache_paths.duplicate()
	library.storage_directory = "user://song_library_regression_%s" % Time.get_ticks_usec()
	library.settings_path = library.storage_directory.path_join("settings.cfg")
	library.package_cache_directory = library.storage_directory.path_join("cache")
	library._bundled_cache_paths = {}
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
	var snowfall_duplicate = library.import_song(library.BUNDLED_SNOWFALL)
	check(snowfall_duplicate.error == "" and snowfall_duplicate.existing and snowfall_duplicate.path == library.BUNDLED_SNOWFALL, "Importing Snowfall should reuse its bundled entry")
	var duplicate_path = library.storage_directory.path_join(library._bundled_hash(library.BUNDLED_SNOWFALL) + ".fvsong")
	created_files.append(duplicate_path)
	check(library._copy_package(library.BUNDLED_SNOWFALL, duplicate_path) == OK, "Create a pre-existing imported copy for upgrade testing")
	check(library._bundled_path_for_hash("e5ded1674f3f8d8a832e37d48bf445a09eb96323851ad26f69d2a069d676fddb") == library.BUNDLED_SNOWFALL, "The previously distributed Snowfall should map to its included entry")

	change_scene_to_file("res://source/view/menu/menu.tscn")
	await scene_changed
	var menu = current_scene
	var library_shader = menu.get_node("%Lcd").material.shader
	check(menu.songs.size() == 2, "Fresh installs and upgraded libraries should show exactly two included songs")
	check(menu.songs.all(func(entry): return entry.bundled), "Both default songs should be marked Included")
	check(menu.get_node("%AppVersion").text == "v" + str(ProjectSettings.get_setting("application/config/version")), "App version should appear below the title")
	check(menu.songs[0].song_version == "1.0.0", "Bundled song should expose its content version")
	var cached_bundle = library._package_path(library.BUNDLED_SONG)
	check(cached_bundle.begins_with(library.package_cache_directory + "/"), "Included song should be cached outside the APK")
	check(FileAccess.get_sha256(cached_bundle) == FileAccess.get_sha256(library.BUNDLED_SONG), "Cached package must match the bundled asset")
	check(library._package_path(library.BUNDLED_SONG) == cached_bundle, "Subsequent loads should reuse the cached package")
	check(root.content_scale_size == Vector2i(360, 800), "Library should use a portrait, touch-sized viewport")
	check(menu.find_child("OpenButton", true, false) == null, "Library should not have a separate Open button")
	check(not menu.status.visible, "Library should not show instruction text on startup")
	check(menu.import_button.custom_minimum_size.y == 44, "Import button should use the more compact touch target")
	check(menu.delete_button.custom_minimum_size.y == menu.import_button.custom_minimum_size.y, "Delete and Import buttons should have matching heights")
	var import_style = menu.import_button.get_theme_stylebox("normal")
	for corner in range(4):
		check(menu.delete_button.get_theme_stylebox("normal").get_corner_radius(corner) == import_style.get_corner_radius(corner), "Delete and Import should have the same corner rounding")
	check(import_style.shadow_color.r == 0 and import_style.shadow_color.g == 0 and import_style.shadow_color.b == 0, "Import must not glow blue while idle")
	check(menu.import_button.get_theme_stylebox("hover") == import_style, "Hover must not make Import look selected")
	check(not menu.import_button.get_theme_stylebox("focus").draw_center, "Keyboard focus should only outline the Import button")
	check(menu.get_node("%Case").get_theme_stylebox("panel").content_margin_bottom >= 32, "Actions should sit above the bottom screws")
	check(menu.import_button.text == "IMPORT", "Import button should use the requested label")
	menu.get_node("%ScreenThemeSelector").buttons[2].pressed.emit()
	check(library.screen_theme_index == 2, "Library color buttons should change the shared screen color")
	check(menu.get_node("%Lcd").material.get_shader_parameter("background_color") == library.SCREEN_THEME_COLORS[2], "Library LCD should apply the selected color")
	check(menu.song_list.get_child(0).custom_minimum_size.y == 70, "Song cards should be about two-thirds their original height")
	for index in range(12):
		menu.song_list.add_child(menu._song_button({"title": "Scroll test %d" % index, "bundled": false}))
	await process_frame
	await process_frame
	var scroll = menu.get_node("%SongScroll")
	check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "Long song lists should overflow into a scrollable area")
	scroll.scroll_vertical = 500
	await process_frame
	check(scroll.scroll_vertical > 0, "Long song lists should scroll")
	menu._refresh()
	await hold_song_card(library.BUNDLED_SONG)
	menu._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not menu.delete_button.visible and menu.delete_song.is_empty(), "Android Back should cancel delete selection")
	menu.song_list.get_child(0).button_down.emit()
	scroll.scroll_started.emit()
	await create_timer(0.7).timeout
	check(not menu.delete_button.visible, "Scrolling should cancel the hold timer")
	menu.song_list.get_child(0).button_up.emit()
	menu.song_list.get_child(0).pressed.emit()
	await process_frame
	check(current_scene == menu, "Releasing a scroll gesture must not open a song")
	var menu_picker = menu.get_node("%ScreenThemeSelector")
	var menu_pixel_scale = Vector2(root.size) / menu.size
	var menu_picker_rendered_size = menu_picker.size * menu_picker.scale * menu_pixel_scale
	var menu_title = menu.song_list.get_child(0).find_children("*", "Label", true, false)[0]
	var menu_font_pixels = menu_title.get_theme_font_size("font_size") * menu_pixel_scale.x
	tap_song_card(library.BUNDLED_SONG)
	await scene_changed
	var player = current_scene
	check(player is Main and player.package != null, "A single song-card tap should enter the player")
	check(player.get_node("%BackButton").visible == (not OS.has_feature("android")), "Menu button should be desktop-only")
	check(player.get_node("%SongTitle").visible == (not OS.has_feature("android")), "Song title should be desktop-only")
	check(player.package.path == cached_bundle, "Included-song playback should use the locally cached package")
	var player_picker = player.get_node("%ScreenThemeSelector")
	var player_pixel_scale = Vector2(root.size) / player.size
	var player_picker_rendered_size = player_picker.size * player_picker.scale * player_pixel_scale
	var player_font_pixels = player.check_button_soprano.get_theme_font_size("font_size") * player_pixel_scale.x
	# The headless display server reports a dummy 64x64 window and no canvas
	# scaling. Compare physical pixels in the graphical test run instead.
	if DisplayServer.get_name() != "headless":
		check(menu_picker_rendered_size.distance_to(player_picker_rendered_size) < 1.0, "Color pickers should render at the same size: menu %s, player %s" % [menu_picker_rendered_size, player_picker_rendered_size])
		check(absf(menu_font_pixels - player_font_pixels * 1.8) <= 2.0, "Song names should use the larger library text size: %s vs %s pixels" % [menu_font_pixels, player_font_pixels])
	check(root.content_scale_size == Vector2i(1920, 1080), "Player should restore its landscape viewport")
	check(player.tracks.size() == 6 and player.song_bars.size() == 70, "Player should read package metadata")
	check(player._sheet_background.material.shader == library_shader, "Menu and player should use the exact same LCD grid shader")
	check(player.screen_theme_color_index == 2, "A song should inherit the menu's screen color")
	player.get_node("%ScreenThemeSelector").buttons[4].pressed.emit()
	check(library.screen_theme_index == 4 and player.screen_theme_color_index == 4, "Player color buttons should update the shared setting")
	check(player.tracks.backing_track.button.button_pressed, "Backing track should be enabled by default")
	check(is_equal_approx(player.tracks.backing_track.player.volume_db, player.unmute), "Backing track should start unmuted")
	check(not player.tracks.original_voices.button.button_pressed, "Reference voices should remain off by default")
	player.texture_button_play.button_pressed = true
	check(player._is_any_audio_playing(), "Package audio should play")
	player._on_speed_button_pressed()
	check(player.speed_factors[player.speed_variant_index] == 0.8, "Speed button should switch package variants")
	player._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	player._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await scene_changed
	check(current_scene.has_node("ImportDialog"), "Back button should return to the library")
	check(root.content_scale_size == Vector2i(360, 800), "Returning should restore the portrait library")
	check(library.selected_song == null, "Returning to the library should release the selected package")
	check(current_scene.get_node("%Lcd").material.get_shader_parameter("background_color") == library.SCREEN_THEME_COLORS[4], "Menu should inherit color changes made in the player")
	var restarted_settings = load("res://songs/song_library.gd").new()
	restarted_settings.settings_path = library.settings_path
	restarted_settings._load_settings()
	check(restarted_settings.screen_theme_index == 4, "Screen color should survive application restart")
	restarted_settings.free()
	check(library.set_screen_theme(99) == ERR_INVALID_PARAMETER and library.screen_theme_index == 4, "Invalid color choices must not change the setting")
	tap_song_card(library.BUNDLED_SNOWFALL)
	await scene_changed
	player = current_scene
	check(player.bpm == 80 and player.beat_in_measure == 4 and player.song_bars.size() == 82, "Bundled Snowfall should retain its score timing and bars")
	check(player.song_marks.size() == 7 and player.tracks.size() == 6, "Bundled Snowfall should retain its marks and tracks")
	check(player.speed_factors == [1.2, 1.0, 0.8, 0.6], "Bundled Snowfall should offer all four speeds")
	player.texture_button_play.button_pressed = true
	check(player._is_any_audio_playing(), "Bundled Snowfall should play")
	player._return_to_library()
	await scene_changed

	fixture_path = "user://song_import_test_%s.fvsong" % Time.get_ticks_usec()
	created_files.append(fixture_path)
	var manifest = {
		"format": "four-vocals-song", "version": 1,
		"title": "Snowfall",
		"timing": {"bpm": 120, "beats_per_bar": 3},
		"score": {"file": "score.svg", "layout": "horizontal", "bars": [{"bar_number": 1, "x": 0}], "score_end_x": 200},
		"tracks": [{"id": "lead", "name": "Lead voice", "role": "vocal", "variants": [{"speed": 1.0, "file": "audio/lead.ogg"}]}],
	}
	write_package(fixture_path, manifest)
	var legacy_song = FvSong.new()
	check(legacy_song.open(fixture_path) == "", "Packages without song_version should still load")
	check(legacy_song.manifest.song_version == "1.0.0", "Unversioned packages should default to 1.0.0")
	legacy_song.reader.close()
	manifest.song_version = "2.1.0"
	write_package(fixture_path, manifest)
	var expected_path = library.storage_directory.path_join(FileAccess.get_sha256(fixture_path) + ".fvsong")
	created_files.append(expected_path)
	menu = current_scene
	await menu._import_song(fixture_path)
	check(menu.songs.size() == 3, "A different version with the same title must remain a separate imported song")
	for index in range(menu.songs.size()):
		if menu.songs[index].path == expected_path:
			check(menu.songs[index].song_version == "2.1.0", "Imported song version should reach the library")
			var details = menu.song_list.get_child(index).find_children("*", "Label", true, false)[1]
			check("v2.1.0" in details.text, "Song cards should display the package version")
	check(FileAccess.file_exists(expected_path), "Import should persist a package in user storage")
	var imported_again = library.import_song(fixture_path)
	check(imported_again.error == "" and imported_again.existing, "Importing identical bytes should reuse the library entry")
	var fresh_library = load("res://songs/song_library.gd").new()
	fresh_library.storage_directory = library.storage_directory
	fresh_library.package_cache_directory = library.package_cache_directory
	var found = false
	for entry in fresh_library.entries():
		found = found or entry.path == expected_path
	check(found, "A fresh library instance should rediscover imported songs")
	fresh_library.free()
	tap_song_card(expected_path)
	await scene_changed
	player = current_scene
	check(player.tracks.has("lead") and player.tracks.size() == 1, "Player should support custom track IDs and optional tracks")
	check(player.button_speed.disabled, "One-speed songs should disable the speed button")
	check(player.beat_in_measure == 3, "Imported meter should reach the player")
	check(player.screen_theme_color_index == 4, "Other songs should use the same screen color")
	player.texture_button_play.button_pressed = true
	check(player.tracks.lead.player.is_playing(), "Custom imported track should play")
	player.texture_button_play.button_pressed = false
	player.button_title.button_pressed = true
	check(player.intonation_voices.size() == 1, "Custom vocal tracks should participate in intonation")
	player._return_to_library()
	await scene_changed
	await hold_song_card(expected_path)
	current_scene.delete_button.pressed.emit()
	check(not FileAccess.file_exists(expected_path), "Delete should remove the imported library copy")
	check(FileAccess.file_exists(fixture_path), "Deleting a song must preserve the original source file")
	check(library.delete_song(fixture_path) != "", "Deletion must reject files outside the library")
	await hold_song_card(library.BUNDLED_SONG)
	current_scene.delete_button.pressed.emit()
	check(current_scene.songs.size() == 1 and current_scene.songs[0].path == library.BUNDLED_SNOWFALL, "Removing the original song must not hide Snowfall")
	await hold_song_card(library.BUNDLED_SNOWFALL)
	current_scene.delete_button.pressed.emit()
	check(current_scene.songs.is_empty(), "Each included song should be independently removable, including imported duplicates")
	fresh_library = load("res://songs/song_library.gd").new()
	fresh_library.storage_directory = library.storage_directory
	check(fresh_library.entries().is_empty(), "Library deletions should persist across restart")
	fresh_library.free()
	var restored = library.import_song(library.BUNDLED_SONG)
	check(restored.error == "" and not restored.existing, "Import should restore a removed included song")
	current_scene._refresh()
	check(current_scene.songs.size() == 1, "Restored song should reappear in the library")
	check(current_scene.songs[0].path == library.BUNDLED_SONG, "Restoring one included song must not restore the other")
	restored = library.import_song(library.BUNDLED_SNOWFALL)
	check(restored.error == "" and not restored.existing, "Snowfall should be independently restorable")
	current_scene._refresh()
	check(current_scene.songs.size() == 2, "Both restored songs should appear without duplicates")

	manifest.version = 2
	write_package(fixture_path, manifest)
	var rejected = library.import_song(fixture_path)
	check(rejected.error != "", "Unsupported format versions should be rejected")
	manifest.version = 1
	manifest.song_version = 7
	write_package(fixture_path, manifest)
	rejected = library.import_song(fixture_path)
	check(rejected.error != "", "Non-string song versions should be rejected")
	manifest.song_version = "2.1.0"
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
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(library.settings_path)
	for cached_path in library._bundled_cache_paths.values():
		DirAccess.remove_absolute(cached_path)
	DirAccess.remove_absolute(library.package_cache_directory)
	DirAccess.remove_absolute(library.storage_directory)
	library.storage_directory = previous_storage
	library.settings_path = previous_settings
	library.screen_theme_index = previous_theme
	library.package_cache_directory = previous_cache_directory
	library._bundled_cache_paths = previous_cached_paths
	current_scene.queue_free()
	await create_timer(0.3).timeout
	print("Song library regression checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)
