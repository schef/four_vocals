class_name SvgScoreTiles extends Control

# Each tile is independently rasterized from the original vector document.
# Gutters keep filtering at tile boundaries from introducing hairline seams.
const TILE_PIXELS = 1024
const GUTTER = 2
const MAX_CACHED_TILES = 12

var source_svg = ""
var root_tag = ""
var source_size = Vector2.ONE
var preview: Texture2D
var tiles: Dictionary = {}
var failed_tiles: Dictionary = {}
var density = 0.0
var visible_tiles: Array[Vector2i] = []
var needed_tiles: Array[Vector2i] = []

func configure(svg: String, dimensions: Vector2, fallback: Texture2D) -> bool:
	# Keep the original viewBox so percentages retain their original meaning.
	# Cropping is a transform inside that viewport, not a new document viewBox.
	var root_expression = RegEx.create_from_string("<svg\\b(?:[^\"'<>]|\"[^\"]*\"|'[^']*')*>")
	var root_match = root_expression.search(svg)
	var root_end = svg.rfind("</svg>")
	if root_match == null or root_end < root_match.get_end():
		return false
	root_tag = root_match.get_string()
	var dimensions_expression = RegEx.create_from_string("\\s(?:width|height|preserveAspectRatio)\\s*=\\s*(?:\"[^\"]*\"|'[^']*')")
	root_tag = dimensions_expression.sub(root_tag, "", true)
	root_tag = root_tag.trim_suffix(">") + ' width="%d" height="%d" preserveAspectRatio="none">' % [TILE_PIXELS + GUTTER * 2, TILE_PIXELS + GUTTER * 2]
	source_svg = svg.substr(root_match.get_end(), root_end - root_match.get_end())
	var transform_expression = RegEx.create_from_string("\\s+transform\\s*=\\s*(?:\"[^\"]*\"|'[^']*')")
	var root_transform = transform_expression.search(root_tag)
	if root_transform != null:
		source_svg = "<g" + root_transform.get_string() + ">" + source_svg + "</g>"
		root_tag = transform_expression.sub(root_tag, "")
	source_size = dimensions
	preview = fallback
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return true

func render_tile(index: Vector2i, pixels_per_unit: float) -> Image:
	var origin = (Vector2(index) * TILE_PIXELS - Vector2.ONE * GUTTER) / pixels_per_unit
	var extent = (TILE_PIXELS + GUTTER * 2) / pixels_per_unit
	var magnification = source_size / extent
	var svg = root_tag + '<g transform="matrix(%.9f 0 0 %.9f %.9f %.9f)">%s</g></svg>' % [
		magnification.x, magnification.y, -origin.x * magnification.x, -origin.y * magnification.y, source_svg]
	var image = Image.new()
	if image.load_svg_from_string(svg) != OK:
		return null
	return image

func _process(_delta):
	if source_svg.is_empty() or size.x <= 0 or size.y <= 0:
		return
	var sheet = get_parent() as TextureRect
	var viewport = sheet.get_parent() as Control
	var local_visible = Rect2(-sheet.position / sheet.scale, viewport.size / sheet.scale)
	local_visible = local_visible.intersection(Rect2(Vector2.ZERO, size))
	if not local_visible.has_area():
		return
	var units_per_local_pixel = source_size / size
	var visible = Rect2(local_visible.position * units_per_local_pixel, local_visible.size * units_per_local_pixel)
	var screen_scale = get_screen_transform().get_scale().abs()
	var requested_density = maxf(screen_scale.x / units_per_local_pixel.x, screen_scale.y / units_per_local_pixel.y)
	# Resolution buckets avoid rerasterizing on every small pinch gesture.
	var next_density = pow(2.0, ceil(log(maxf(requested_density, 0.000001)) / log(2.0) * 2.0) / 2.0)
	# Bound even unusually large windows to at most nine visible tiles.
	var viewport_units = viewport.size / sheet.scale * units_per_local_pixel
	next_density = minf(next_density, 2048.0 / maxf(viewport_units.x, viewport_units.y))
	if not is_equal_approx(next_density, density):
		density = next_density
		tiles.clear()
		failed_tiles.clear()
	visible_tiles.clear()
	var first = Vector2i((visible.position * density / TILE_PIXELS).floor())
	var last = Vector2i((visible.end * density / TILE_PIXELS).ceil()) - Vector2i.ONE
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			visible_tiles.append(Vector2i(x, y))
	needed_tiles = visible_tiles.duplicate()
	var columns = ceili(source_size.x * density / TILE_PIXELS)
	for x in [last.x + 1, first.x - 1]:
		if x >= 0 and x < columns:
			for y in range(first.y, last.y + 1):
				if needed_tiles.size() < MAX_CACHED_TILES:
					needed_tiles.append(Vector2i(x, y))
	# Only one rasterization per frame, prioritizing visible sections. Until a
	# section is ready, draw its preview crop so seeking never shows a blank.
	for index in needed_tiles:
		if not tiles.has(index) and not failed_tiles.has(index):
			var image = render_tile(index, density)
			if image == null:
				failed_tiles[index] = true
			else:
				if tiles.size() >= MAX_CACHED_TILES:
					for cached_index in tiles.keys():
						if cached_index not in needed_tiles:
							tiles.erase(cached_index)
							break
				tiles[index] = ImageTexture.create_from_image(image)
			break
	queue_redraw()

func _draw():
	if density <= 0 or preview == null:
		return
	var local_pixels_per_raster_pixel = size / (source_size * density)
	for index in visible_tiles:
		var destination = Rect2(Vector2(index) * TILE_PIXELS * local_pixels_per_raster_pixel, Vector2.ONE * TILE_PIXELS * local_pixels_per_raster_pixel)
		destination = destination.intersection(Rect2(Vector2.ZERO, size))
		if tiles.has(index):
			var source = Rect2(Vector2.ONE * GUTTER, destination.size / local_pixels_per_raster_pixel)
			draw_texture_rect_region(tiles[index], destination, source)
		else:
			var ratio = preview.get_size() / size
			draw_texture_rect_region(preview, destination, Rect2(destination.position * ratio, destination.size * ratio))
