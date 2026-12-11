extends Node

signal screen_theme_changed(index: int)

const BUNDLED_SONG = "res://songs/love-is-just-around-the-corner.fvsong"
const LIBRARY_DIRECTORY = "user://songs"
const SCREEN_THEME_COLORS = [
	Color(0.62, 0.72, 0.45, 1),
	Color(0.86, 0.88, 0.82, 1),
	Color(0.56, 0.78, 0.92, 1),
	Color(0.94, 0.62, 0.78, 1),
	Color(0.92, 0.82, 0.42, 1),
]
const SCREEN_THEME_NAMES = ["Green", "White", "Blue", "Pink", "Yellow"]

var selected_song: FvSong
var storage_directory = LIBRARY_DIRECTORY
var settings_path = "user://settings.cfg"
var screen_theme_index = 0
var package_cache_directory = "user://song_cache"
var _bundled_digest = ""
var _bundled_cache_path = ""
var _song_titles: Dictionary = {}

func _ready():
	get_tree().quit_on_go_back = false
	_load_settings()

func _load_settings():
	var settings = ConfigFile.new()
	if settings.load(settings_path) == OK:
		var index = settings.get_value("appearance", "screen_theme", 0)
		if index is int and index >= 0 and index < SCREEN_THEME_COLORS.size():
			screen_theme_index = index

func set_screen_theme(index: int) -> Error:
	if index < 0 or index >= SCREEN_THEME_COLORS.size():
		return ERR_INVALID_PARAMETER
	var settings = ConfigFile.new()
	var error = settings.load(settings_path)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_error("Cannot read screen-color settings.")
		return error
	settings.set_value("appearance", "screen_theme", index)
	var temporary = settings_path + "." + Crypto.new().generate_random_bytes(8).hex_encode() + ".tmp"
	error = settings.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, settings_path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
		push_error("Cannot save screen-color settings.")
		return error
	screen_theme_index = index
	screen_theme_changed.emit(index)
	return OK

func configure_window(for_player: bool):
	get_window().content_scale_size = Vector2i(1920, 1080) if for_player else Vector2i(360, 800)
	if OS.has_feature("mobile"):
		# Let the new scene finish entering the tree before Android resizes its surface.
		_apply_orientation.call_deferred(for_player)

func _apply_orientation(for_player: bool):
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE if for_player else DisplayServer.SCREEN_PORTRAIT)

func _bundled_hash() -> String:
	if _bundled_digest.is_empty():
		_bundled_digest = FileAccess.get_sha256(BUNDLED_SONG)
	return _bundled_digest

func _package_path(path: String) -> String:
	if path != BUNDLED_SONG:
		return path
	if not _bundled_cache_path.is_empty() and FileAccess.file_exists(_bundled_cache_path):
		return _bundled_cache_path
	var digest = _bundled_hash()
	if digest.is_empty() or DirAccess.make_dir_recursive_absolute(package_cache_directory) != OK:
		return path
	var cached = package_cache_directory.path_join(digest + ".fvsong")
	if not FileAccess.file_exists(cached):
		# Random reads of a ZIP nested in a compressed APK asset can repeatedly
		# inflate that asset. Copy it once to ordinary storage before ZIPReader opens it.
		var temporary = cached + "." + Crypto.new().generate_random_bytes(8).hex_encode() + ".tmp"
		if _copy_package(path, temporary) != OK:
			DirAccess.remove_absolute(temporary)
			return path
		if FileAccess.get_sha256(temporary) != digest or DirAccess.rename_absolute(temporary, cached) != OK:
			DirAccess.remove_absolute(temporary)
			return path
	_bundled_cache_path = cached
	return cached

func _copy_package(source_path: String, destination_path: String) -> Error:
	# FileAccess resolves Android's sparse resource pack and content URIs;
	# DirAccess.copy_absolute does not reliably resolve packed APK assets.
	var source = FileAccess.open(source_path, FileAccess.READ)
	if source == null:
		return FileAccess.get_open_error()
	var destination = FileAccess.open(destination_path, FileAccess.WRITE)
	if destination == null:
		return FileAccess.get_open_error()
	while source.get_position() < source.get_length():
		var remaining = source.get_length() - source.get_position()
		var chunk = source.get_buffer(mini(1024 * 1024, remaining))
		if chunk.is_empty():
			return ERR_FILE_CANT_READ
		destination.store_buffer(chunk)
		if destination.get_error() != OK:
			return destination.get_error()
	destination.close()
	source.close()
	return OK

func entries() -> Array:
	var paths = []
	if not FileAccess.file_exists(storage_directory.path_join(".bundled-hidden")):
		paths.append(BUNDLED_SONG)
	var directory = DirAccess.open(storage_directory)
	if directory != null:
		for filename in directory.get_files():
			if filename.ends_with(".fvsong"):
				paths.append(storage_directory.path_join(filename))
	var result = []
	for path in paths:
		if not _song_titles.has(path):
			_song_titles[path] = FvSong.new().title_from_archive(_package_path(path))
		var title = _song_titles[path]
		result.append({"path": path, "title": title, "bundled": path == BUNDLED_SONG})
	result.sort_custom(func(a, b): return a.title.naturalnocasecmp_to(b.title) < 0)
	return result

func select_song(path: String) -> String:
	var song = FvSong.new()
	var error = song.open(_package_path(path))
	if error == "":
		selected_song = song
	return error

func import_song(path: String) -> Dictionary:
	var source = FileAccess.open(path, FileAccess.READ)
	if source == null or source.get_length() > FvSong.MAX_ARCHIVE_BYTES:
		return {"error": "Cannot read this file, or it exceeds the 512 MiB import limit."}
	source.close()
	if DirAccess.make_dir_recursive_absolute(storage_directory) != OK:
		return {"error": "Cannot create the song library."}
	var temporary = storage_directory.path_join(Crypto.new().generate_random_bytes(16).hex_encode() + ".tmp")
	if _copy_package(path, temporary) != OK:
		DirAccess.remove_absolute(temporary)
		return {"error": "Cannot copy the song into the library."}
	var song = FvSong.new()
	var error = song.open(temporary)
	if error == "":
		song.reader.close()
	if error != "":
		DirAccess.remove_absolute(temporary)
		return {"error": error}
	var digest = FileAccess.get_sha256(temporary)
	if digest.is_empty():
		DirAccess.remove_absolute(temporary)
		return {"error": "Cannot verify the imported file."}
	var destination = storage_directory.path_join(digest + ".fvsong")
	if digest == _bundled_hash():
		DirAccess.remove_absolute(temporary)
		var hidden_marker = storage_directory.path_join(".bundled-hidden")
		var was_hidden = FileAccess.file_exists(hidden_marker)
		if was_hidden and DirAccess.remove_absolute(hidden_marker) != OK:
			return {"error": "Cannot restore the included song to the library."}
		return {"error": "", "path": BUNDLED_SONG, "existing": not was_hidden}
	if FileAccess.file_exists(destination):
		DirAccess.remove_absolute(temporary)
		return {"error": "", "path": destination, "existing": true}
	if DirAccess.rename_absolute(temporary, destination) != OK:
		DirAccess.remove_absolute(temporary)
		return {"error": "Cannot save the imported song."}
	return {"error": "", "path": destination, "existing": false}

func delete_song(path: String) -> String:
	if path == BUNDLED_SONG:
		# The APK's assets are read-only; remember that this entry was removed.
		if DirAccess.make_dir_recursive_absolute(storage_directory) != OK:
			return "Cannot update the song library."
		var marker = FileAccess.open(storage_directory.path_join(".bundled-hidden"), FileAccess.WRITE)
		if marker == null:
			return "Cannot remove the included song from the library."
		marker.close()
	else:
		if path.get_base_dir() != storage_directory or path.get_extension() != "fvsong":
			return "Only songs in the app's library can be deleted."
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			return "Cannot delete this song."
	_song_titles.erase(path)
	if selected_song != null and (selected_song.path == path or (path == BUNDLED_SONG and selected_song.path == _bundled_cache_path)):
		selected_song = null
	return ""
