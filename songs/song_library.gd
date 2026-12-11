extends Node

const BUNDLED_SONG = "res://songs/love-is-just-around-the-corner.fvsong"
const LIBRARY_DIRECTORY = "user://songs"

var selected_song: FvSong

func _ready():
	get_tree().quit_on_go_back = false

func entries() -> Array:
	var paths = [BUNDLED_SONG]
	var directory = DirAccess.open(LIBRARY_DIRECTORY)
	if directory != null:
		for filename in directory.get_files():
			if filename.ends_with(".fvsong"):
				paths.append(LIBRARY_DIRECTORY.path_join(filename))
	var result = []
	for path in paths:
		var title = FvSong.new().title_from_archive(path)
		result.append({"path": path, "title": title, "bundled": path == BUNDLED_SONG})
	result.sort_custom(func(a, b): return a.title.naturalnocasecmp_to(b.title) < 0)
	return result

func select_song(path: String) -> String:
	var song = FvSong.new()
	var error = song.open(path)
	if error == "":
		selected_song = song
	return error

func import_song(path: String) -> Dictionary:
	var source = FileAccess.open(path, FileAccess.READ)
	if source == null or source.get_length() > FvSong.MAX_ARCHIVE_BYTES:
		return {"error": "Cannot read this file, or it exceeds the 512 MiB import limit."}
	source.close()
	if DirAccess.make_dir_recursive_absolute(LIBRARY_DIRECTORY) != OK:
		return {"error": "Cannot create the song library."}
	var temporary = LIBRARY_DIRECTORY.path_join(Crypto.new().generate_random_bytes(16).hex_encode() + ".tmp")
	if DirAccess.copy_absolute(path, temporary) != OK:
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
	var destination = LIBRARY_DIRECTORY.path_join(digest + ".fvsong")
	if digest == FileAccess.get_sha256(BUNDLED_SONG):
		DirAccess.remove_absolute(temporary)
		return {"error": "", "path": BUNDLED_SONG, "existing": true}
	if FileAccess.file_exists(destination):
		DirAccess.remove_absolute(temporary)
		return {"error": "", "path": destination, "existing": true}
	if DirAccess.rename_absolute(temporary, destination) != OK:
		DirAccess.remove_absolute(temporary)
		return {"error": "Cannot save the imported song."}
	return {"error": "", "path": destination, "existing": false}
