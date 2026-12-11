extends Control

@onready var song_list: ItemList = %SongList
@onready var status: Label = %Status
@onready var open_button: Button = %OpenButton
@onready var import_button: Button = %ImportButton
@onready var file_dialog: FileDialog = %ImportDialog

var songs: Array = []
var busy = false

func _notification(what):
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()

func _ready():
	open_button.pressed.connect(_open_selected)
	import_button.pressed.connect(func(): file_dialog.popup_centered_ratio(0.8))
	file_dialog.file_selected.connect(_import_song)
	song_list.item_selected.connect(func(_index): open_button.disabled = false)
	song_list.item_activated.connect(func(_index): _open_selected())
	_refresh()
	status.text = "Select a song, or import a .fvsong file from disk."

func _refresh(selected_path = ""):
	songs = SongLibrary.entries()
	song_list.clear()
	var selected_index = 0
	for index in range(songs.size()):
		var entry = songs[index]
		var suffix = "  ·  Included" if entry.bundled else ""
		song_list.add_item(entry.title + suffix)
		song_list.set_item_tooltip(index, entry.path)
		if entry.path == selected_path:
			selected_index = index
	open_button.disabled = songs.is_empty()
	if not songs.is_empty():
		song_list.select(selected_index)

func _set_busy(value: bool):
	busy = value
	open_button.disabled = value or songs.is_empty()
	import_button.disabled = value
	song_list.mouse_filter = Control.MOUSE_FILTER_IGNORE if value else Control.MOUSE_FILTER_STOP

func _open_selected():
	if busy or song_list.get_selected_items().is_empty():
		return
	var entry = songs[song_list.get_selected_items()[0]]
	_set_busy(true)
	status.text = "Loading " + entry.title + "…"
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
	status.text = "Validating and importing song…"
	await get_tree().process_frame
	var result = SongLibrary.import_song(path)
	if result.error != "":
		status.text = "Import failed: " + result.error
	else:
		_refresh(result.path)
		status.text = "This song is already in your library." if result.existing else "Song imported. Select Open song to play."
	_set_busy(false)
