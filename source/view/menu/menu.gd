extends Control

const song_path = "res://songs"
@onready var song_list: VBoxContainer = %SongList

func get_song(dir_name: String) -> Dictionary:
	var song = {}
	var dir: DirAccess = DirAccess.open(dir_name)
	for s in dir.get_files():
		if s == "metadata.json":
			song["metadata"] = dir_name + "/" + s
			var file = FileAccess.open(song["metadata"], FileAccess.READ)
			var metadata = JSON.parse_string(file.get_as_text())
		if s == "music_sheet.png":
			song["music_sheet"] = dir_name + "/" + s
	return song

func get_songs() -> Array:
	var songs: Array = []
	var dir: DirAccess = DirAccess.open(song_path)
	for d in dir.get_directories():
		songs.append(get_song(song_path + "/" + d))
	return songs
	
	

func _ready():
	print(get_songs())

func _process(delta):
	pass
