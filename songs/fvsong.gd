class_name FvSong extends RefCounted

const MAX_ARCHIVE_BYTES = 512 * 1024 * 1024
const MAX_MEMBER_BYTES = 128 * 1024 * 1024
const MAX_MANIFEST_BYTES = 1024 * 1024
const DEFAULT_SONG_VERSION = "1.0.0"

var path = ""
var manifest: Dictionary = {}
var score_texture: Texture2D
var score_svg = ""
var score_height = 1.0
var score_width = 1.0
var member_sizes: Dictionary = {}
var reader = ZIPReader.new()

func open(package_path: String) -> String:
	reader = ZIPReader.new()
	member_sizes.clear()
	manifest.clear()
	path = package_path
	var error = _check_archive()
	if error != "":
		return error
	if reader.open(path) != OK:
		return "Cannot open the song archive."
	error = _load_contents()
	if error != "":
		reader.close()
	return error

func _check_archive() -> String:
	# Inspect uncompressed sizes before ZIPReader allocates member buffers.
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "Cannot read the selected file."
	var length = file.get_length()
	if length < 22 or length > MAX_ARCHIVE_BYTES:
		return "Song archives must be between 22 bytes and 512 MiB."
	file.seek(maxi(0, length - 65557))
	var tail = file.get_buffer(mini(length, 65557))
	var end_index = -1
	for index in range(tail.size() - 22, -1, -1):
		if tail.decode_u32(index) == 0x06054b50 and index + 22 + tail.decode_u16(index + 20) == tail.size():
			end_index = index
			break
	if end_index < 0:
		return "The file is not a supported ZIP archive."
	var count = tail.decode_u16(end_index + 10)
	var directory_size = tail.decode_u32(end_index + 12)
	var directory_offset = tail.decode_u32(end_index + 16)
	if tail.decode_u16(end_index + 4) != 0 or tail.decode_u16(end_index + 6) != 0 or count != tail.decode_u16(end_index + 8):
		return "Multi-volume archives are not supported."
	if count == 0 or count > 512 or directory_size > MAX_MANIFEST_BYTES or directory_offset + directory_size > length - 22:
		return "The ZIP directory is invalid or exceeds package limits."
	file.seek(directory_offset)
	var directory = file.get_buffer(directory_size)
	var position = 0
	var total_size = 0
	for index in range(count):
		if position + 46 > directory.size() or directory.decode_u32(position) != 0x02014b50:
			return "The ZIP directory is damaged."
		var flags = directory.decode_u16(position + 8)
		var method = directory.decode_u16(position + 10)
		var size = directory.decode_u32(position + 24)
		var name_size = directory.decode_u16(position + 28)
		var entry_size = 46 + name_size + directory.decode_u16(position + 30) + directory.decode_u16(position + 32)
		if position + entry_size > directory.size():
			return "The ZIP directory is truncated."
		var name_bytes = directory.slice(position + 46, position + 46 + name_size)
		if 0 in name_bytes:
			return "Archive filenames must not contain NUL bytes."
		var name = name_bytes.get_string_from_utf8()
		var unix_mode = directory.decode_u32(position + 38) >> 16
		if (flags & 1) != 0 or method not in [0, 8] or (unix_mode & 0xf000) == 0xa000:
			return "Encrypted files, symbolic links, or unsupported ZIP compression found."
		if not _safe_path(name.trim_suffix("/")) or member_sizes.has(name):
			return "Unsafe or duplicate archive path: " + name
		if size > MAX_MEMBER_BYTES:
			return "An archive member exceeds the 128 MiB limit."
		total_size += size
		if total_size > MAX_ARCHIVE_BYTES:
			return "Uncompressed song data exceeds 512 MiB."
		member_sizes[name] = size
		position += entry_size
	if position != directory.size():
		return "The ZIP directory has unexpected data."
	return ""

func summary_from_archive(package_path: String) -> Dictionary:
	path = package_path
	var summary = {"title": path.get_file().get_basename(), "song_version": DEFAULT_SONG_VERSION}
	if _check_archive() != "" or not member_sizes.has("manifest.json") or member_sizes["manifest.json"] > MAX_MANIFEST_BYTES:
		return summary
	if reader.open(path) != OK:
		return summary
	var parsed = JSON.parse_string(reader.read_file("manifest.json").get_string_from_utf8())
	reader.close()
	if parsed is Dictionary and _text(parsed.get("title")):
		summary.title = parsed.title
		if _text(parsed.get("song_version")):
			summary.song_version = parsed.song_version.strip_edges()
	return summary

func _safe_path(value: String) -> bool:
	if value.is_empty() or value.contains("\\") or value.contains(":"):
		return false
	for part in value.split("/"):
		if part in ["", ".", ".."]:
			return false
	return true

func _number(value) -> bool:
	return (value is float or value is int) and is_finite(float(value))

func _text(value) -> bool:
	return value is String and not value.strip_edges().is_empty()

func _asset(value) -> bool:
	return value is String and _safe_path(value) and member_sizes.has(value) and not value.ends_with("/")

func _has_offsets(value: Dictionary) -> bool:
	for key in value:
		if key in ["start_beat", "offset_seconds", "start_offset"] or str(key).ends_with("_start_position"):
			return true
	return false

func _load_contents() -> String:
	if not member_sizes.has("manifest.json") or member_sizes["manifest.json"] > MAX_MANIFEST_BYTES:
		return "A manifest.json of at most 1 MiB is required."
	var parsed = JSON.parse_string(reader.read_file("manifest.json").get_string_from_utf8())
	if not parsed is Dictionary:
		return "The song manifest is not valid JSON."
	manifest = parsed
	if _has_offsets(manifest):
		return "Version 1 does not support audio offsets."
	if manifest.get("format") != "four-vocals-song" or manifest.get("version") != 1:
		return "Unsupported song format or version (expected .fvsong version 1)."
	if not _text(manifest.get("title")):
		return "The song needs a title."
	var song_version = manifest.get("song_version", DEFAULT_SONG_VERSION)
	if not _text(song_version):
		return "song_version must be a nonempty string."
	manifest.song_version = song_version.strip_edges()
	var timing = manifest.get("timing")
	if not timing is Dictionary:
		return "The song needs timing metadata."
	var bpm = timing.get("bpm")
	var meter = timing.get("beats_per_bar")
	if not _number(bpm) or bpm <= 0 or not _number(meter) or meter <= 0 or meter != floor(meter):
		return "Tempo and beats_per_bar must be positive; beats_per_bar must be an integer."
	var score = manifest.get("score")
	if not score is Dictionary or score.get("layout") != "horizontal" or not _asset(score.get("file")):
		return "A horizontal SVG score is required."
	var bars = score.get("bars")
	if not bars is Array or bars.is_empty():
		return "The score needs bar coordinates."
	var numbers = []
	var last_x = -1.0
	for bar in bars:
		if not bar is Dictionary:
			return "Invalid bar metadata."
		var number = bar.get("bar_number")
		var x = bar.get("x")
		if not _number(number) or number != floor(number) or number in numbers or not _number(x) or x < 0 or x <= last_x:
			return "Bar numbers must be unique integers and coordinates must increase."
		numbers.append(number)
		last_x = x
	var end_x = score.get("score_end_x")
	if not _number(end_x) or end_x <= last_x:
		return "score_end_x must follow the last bar."
	var marks = manifest.get("marks", [])
	if not marks is Array:
		return "Invalid rehearsal marks."
	for mark in marks:
		if not mark is Dictionary or mark.get("bar_number") not in numbers or not _text(mark.get("name")):
			return "A rehearsal mark references an invalid bar or name."
	var error = _validate_tracks()
	if error != "":
		return error
	return _load_score()

func _validate_tracks() -> String:
	var tracks = manifest.get("tracks")
	if not tracks is Array or tracks.is_empty():
		return "At least one audio track is required."
	var ids = []
	for track in tracks:
		if not track is Dictionary or not _text(track.get("id")) or track.get("id") in ids or not _text(track.get("name")):
			return "Track IDs must be unique and each track needs a name."
		ids.append(track.id)
		if track.get("role") not in ["vocal", "backing", "reference"]:
			return "Unknown track role."
		if _has_offsets(track):
			return "Version 1 does not support audio offsets."
		var variants = track.get("variants")
		if not variants is Array or variants.is_empty():
			return "Each track needs audio variants."
		var speeds = []
		for variant in variants:
			if not variant is Dictionary:
				return "Invalid audio variant."
			var speed = variant.get("speed")
			if not _number(speed) or speed <= 0 or speed in speeds or not _asset(variant.get("file")):
				return "Invalid variant speed or missing audio file."
			if _has_offsets(variant):
				return "Version 1 does not support audio offsets."
			speeds.append(speed)
			if audio_stream(track.id, speed) == null:
				return "Cannot decode OGG Vorbis audio: " + variant.file
		if 1.0 not in speeds:
			return "Each track needs a normal-speed variant."
	return ""

func _load_score() -> String:
	var svg = reader.read_file(manifest.score.file).get_string_from_utf8()
	var parser = XMLParser.new()
	if parser.open_buffer(svg.to_utf8_buffer()) != OK:
		return "Cannot parse the SVG score."
	var view_box = PackedStringArray()
	var width_attribute = ""
	var height_attribute = ""
	var found_svg = false
	while parser.read() == OK:
		if parser.get_node_type() == XMLParser.NODE_ELEMENT and parser.get_node_name() == "svg" and not found_svg:
			found_svg = true
			view_box = parser.get_named_attribute_value_safe("viewBox").replace(",", " ").split(" ", false)
			width_attribute = parser.get_named_attribute_value_safe("width")
			height_attribute = parser.get_named_attribute_value_safe("height")
		if parser.get_node_type() == XMLParser.NODE_ELEMENT:
			for index in range(parser.get_attribute_count()):
				if parser.get_attribute_name(index) in ["href", "xlink:href"]:
					var reference = parser.get_attribute_value(index)
					if not reference.begins_with("#") and not reference.begins_with("data:"):
						return "The SVG must not reference external files or URLs."
	if view_box.size() != 4:
		return "The SVG needs a viewBox."
	for value in view_box:
		if not value.is_valid_float() or not is_finite(value.to_float()):
			return "Invalid SVG dimensions."
	score_width = view_box[2].to_float()
	var height = view_box[3].to_float()
	if view_box[0].to_float() != 0 or view_box[1].to_float() != 0 or score_width <= 0 or height <= 0 or manifest.score.score_end_x > score_width:
		return "Score coordinates do not fit the SVG viewBox."
	# Keep rasterization bounded, including very long horizontal scores.
	var pixel_width = _svg_length(width_attribute, score_width)
	var pixel_height = _svg_length(height_attribute, height)
	if pixel_width <= 0 or pixel_height <= 0:
		return "Unsupported SVG width or height."
	var texture_limit = 16384.0
	if OS.has_feature("web"):
		var browser_limit = JavaScriptBridge.eval("""
			const gl = document.getElementById('canvas').getContext('webgl2');
			gl ? gl.getParameter(gl.MAX_TEXTURE_SIZE) : 4096;
		""")
		texture_limit = minf(texture_limit, float(browser_limit))
	var scale_factor = minf(1.0, texture_limit / maxf(pixel_width, pixel_height))
	if pixel_width * pixel_height * scale_factor * scale_factor > 32 * 1024 * 1024:
		return "The score image exceeds the 32-megapixel limit."
	var image = Image.new()
	if image.load_svg_from_string(svg, scale_factor) != OK:
		return "Cannot render the SVG score."
	if maxi(image.get_width(), image.get_height()) > int(texture_limit):
		var resize_scale = texture_limit / maxi(image.get_width(), image.get_height())
		image.resize(maxi(1, floori(image.get_width() * resize_scale)), maxi(1, floori(image.get_height() * resize_scale)))
	score_texture = ImageTexture.create_from_image(image)
	score_svg = svg
	score_height = height
	return ""

func _svg_length(value: String, fallback: float) -> float:
	if value.is_empty():
		return fallback
	var expression = RegEx.create_from_string("^\\s*([0-9]+(?:\\.[0-9]*)?(?:[eE][+-]?[0-9]+)?)\\s*(px|pt|pc|in|cm|mm|%)?\\s*$")
	var result = expression.search(value)
	if result == null:
		return -1.0
	var units = {"": 1.0, "px": 1.0, "pt": 96.0 / 72.0, "pc": 16.0, "in": 96.0, "cm": 96.0 / 2.54, "mm": 96.0 / 25.4, "%": fallback / 100.0}
	var length = result.get_string(1).to_float() * units[result.get_string(2)]
	return length if is_finite(length) else -1.0

func audio_stream(track_id: String, speed: float) -> AudioStream:
	for track in manifest.tracks:
		if track.id == track_id:
			for variant in track.variants:
				if is_equal_approx(variant.speed, speed):
					return AudioStreamOggVorbis.load_from_buffer(reader.read_file(variant.file))
	return null

func speeds() -> Array:
	var result = []
	for variant in manifest.tracks[0].variants:
		result.append(float(variant.speed))
	for track in manifest.tracks:
		var available = []
		for variant in track.variants:
			available.append(float(variant.speed))
		for speed in result.duplicate():
			if speed not in available:
				result.erase(speed)
	result.sort()
	result.reverse()
	return result
