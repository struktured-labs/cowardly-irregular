extends GutTest
## A painted backdrop (a single PNG per terrain) is drawn at a WHOLE-number scale, centred, nearest-filtered.
## Before: KEEP_ASPECT_COVERED stretched the 512x256 pictures by 2.8125, so every source pixel was 2 or 3 screen px.

const BB = preload("res://src/battle/BattleBackground.gd")

var _bg: Control = null


func after_each() -> void:
	if _bg and is_instance_valid(_bg):
		_bg.free()
	_bg = null


func _painted_terrains() -> Array:
	var out: Array = []
	for t in BB.BACKDROP_PATHS.keys():
		if BB.LAYERED_BACKDROPS.has(t):
			continue  # drawn from layers, judged by test_a_layered_battle_backdrop_stays_pixel_true
		if ResourceLoader.exists(str(BB.BACKDROP_PATHS[t])):
			out.append(t)
	return out


func _rect_for(terrain: int) -> TextureRect:
	if _bg and is_instance_valid(_bg):
		_bg.free()
	_bg = BB.new()
	add_child(_bg)
	_bg.size = Vector2(1280, 720)
	_bg.current_terrain = terrain
	_bg._draw_background_immediate()
	return _bg.get("_artist_backdrop_rect") as TextureRect


func _draws_nearest(item: CanvasItem) -> bool:
	## An inherited filter resolves up the tree to the project default (0 = nearest there).
	var node: Node = item
	while node is CanvasItem:
		var f := (node as CanvasItem).texture_filter
		if f != CanvasItem.TEXTURE_FILTER_PARENT_NODE:
			return f == CanvasItem.TEXTURE_FILTER_NEAREST
		node = node.get_parent()
	return int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", 1)) == 0


func test_every_painted_backdrop_uses_whole_screen_pixels() -> void:
	var terrains := _painted_terrains()
	assert_gt(terrains.size(), 8, "FLOOR: the painted backdrops were found (%d)" % terrains.size())
	var vp := Vector2(1280, 720)
	var judged := 0
	for t in terrains:
		var rect := _rect_for(t)
		var name := str(BB.BACKDROP_PATHS[t]).get_file()
		assert_not_null(rect, "%s is drawn as a painted backdrop" % name)
		if rect == null:
			continue
		var native := rect.texture.get_size()
		var k := rect.size / native
		assert_eq(k.x, floorf(k.x), "%s: the horizontal scale is a whole number (%.4f)" % [name, k.x])
		assert_eq(k.x, k.y, "%s: one scale both ways, so a source pixel stays square" % name)
		assert_true(rect.size.x >= vp.x and rect.size.y >= vp.y, "%s: it covers the screen (%s)" % [name, rect.size])
		assert_eq(rect.position, ((vp - rect.size) * 0.5).floor(), "%s: centred on a whole pixel" % name)
		assert_true(_draws_nearest(rect), "%s: the filter it draws with is nearest" % name)
		judged += 1
	assert_eq(judged, terrains.size(), "CONTROL: every painted backdrop was judged")


func test_the_scale_is_the_smallest_that_covers() -> void:
	## Twice as large as needed would throw away most of the picture: the cover scale, not just any integer.
	assert_eq(BB.integer_cover_scale(Vector2(512, 256), Vector2(1280, 720)), 3, "512x256 covers 1280x720 at 3x")
	assert_eq(BB.integer_cover_scale(Vector2(320, 180), Vector2(1280, 720)), 4, "320x180 covers it at exactly 4x")
	var rect := _rect_for(BB.TerrainType.ICE)
	assert_not_null(rect, "ICE draws its painted backdrop")
	if rect:
		assert_eq(rect.size, rect.texture.get_size() * 3, "ice_battle.png is drawn at 3x")


func test_painted_motes_step_on_the_source_grid_and_leave_with_the_painting() -> void:
	var rect := _rect_for(BB.TerrainType.ICE)
	var motes = rect.get_node("PaintedMotes")
	assert_eq(motes.scale, rect.size / rect.texture.get_size())
	var first: Vector2 = motes.pixel_at(1)
	motes._process(0.0625)
	assert_eq(motes.pixel_at(1), first)
	motes._process(0.9375)
	assert_eq(motes.pixel_at(1).y, first.y + 8.0)
	assert_eq(motes.pixel_at(2).y, 146.0, "distant snow falls at half speed")
	motes._process(120.0)
	for i in 24:
		var pixel: Vector2 = motes.pixel_at(i)
		assert_eq(pixel, pixel.floor())
		assert_true(Rect2(Vector2.ZERO, rect.texture.get_size()).has_point(pixel))
	_bg.current_terrain = BB.TerrainType.PLAINS
	_bg._draw_background_immediate()
	assert_true(rect.is_queued_for_deletion())
