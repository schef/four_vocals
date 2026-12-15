extends SceneTree

var failures = 0

func check(condition: bool, message: String):
	if not condition:
		failures += 1
		push_error(message)

func _initialize():
	call_deferred("run_checks")

func run_checks():
	var svg = '''<?xml version="1.0"?>
<svg xmlns="http://www.w3.org/2000/svg" width="256" height="64" viewBox="0 0 256 64">
<defs><clipPath id="clip"><rect x="4" y="4" width="248" height="56"/></clipPath></defs>
<g clip-path="url(#clip)">
<rect width="100%" height="100%" fill="white"/>
<g transform="translate(0 8)"><path d="M0 16 Q128 -12 256 16" fill="none" stroke="black" stroke-width="1"/></g>
<rect x="45%" y="50%" width="10%" height="25%" fill="black"/>
<path d="M120 2L136 60" stroke="black" stroke-width="0.5"/>
</g></svg>'''
	var reference = Image.new()
	check(reference.load_svg_from_string(svg, 8.0) == OK, "Render the reference SVG")
	var viewport = Control.new()
	viewport.size = Vector2(1024, 512)
	root.add_child(viewport)
	var sheet = TextureRect.new()
	sheet.texture = ImageTexture.create_from_image(reference)
	sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheet.size = Vector2(2048, 512)
	viewport.add_child(sheet)
	var renderer = SvgScoreTiles.new()
	sheet.add_child(renderer)
	check(renderer.configure(svg, Vector2(256, 64), sheet.texture), "Configure one SVG for tiled rendering")
	renderer.set_process(false)
	var left = renderer.render_tile(Vector2i.ZERO, 8.0)
	var right = renderer.render_tile(Vector2i(1, 0), 8.0)
	check(left != null and right != null, "Render adjacent sections")
	check(left.get_size() == Vector2i(1028, 1028), "Tile allocations have a bounded size including gutters")
	var largest_difference = 0.0
	for x in range(1008, 1040):
		for y in range(512):
			var tile = left if x < 1024 else right
			var tile_x = x + 2 if x < 1024 else x - 1024 + 2
			var expected = reference.get_pixel(x, y)
			var actual = tile.get_pixel(tile_x, y + 2)
			largest_difference = maxf(largest_difference, absf(expected.r - actual.r))
			largest_difference = maxf(largest_difference, absf(expected.a - actual.a))
	check(largest_difference < 0.03, "Section boundaries preserve curves, transforms, percentages and clipping (difference %s)" % largest_difference)
	# Pan through more sections than fit in the cache and change zoom. The
	# visible set must remain covered while old sections are evicted.
	sheet.size = Vector2(8192, 2048)
	for x in range(0, 7000, 500):
		sheet.position.x = -x
		for frame in range(6):
			renderer._process(0.0)
		check(renderer.tiles.size() <= renderer.MAX_CACHED_TILES, "Panning must keep the tile cache bounded")
		for index in renderer.visible_tiles:
			check(renderer.tiles.has(index), "Visible sections should be prioritized over prefetch")
	var old_density = renderer.density
	sheet.scale = Vector2(2, 2)
	renderer._process(0.0)
	check(renderer.density > old_density, "Zooming requests higher-resolution vector rendering")
	check(not renderer.configure("not an svg", Vector2.ONE, sheet.texture), "Invalid roots retain the preview fallback")
	viewport.queue_free()
	print("Score tile regression checks: %d failure(s)" % failures)
	quit(0 if failures == 0 else 1)
