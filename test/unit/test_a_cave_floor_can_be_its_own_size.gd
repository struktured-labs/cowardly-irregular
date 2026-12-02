extends GutTest

## struktured 2026-11-30 (via cowir-main 29782): the dragon caves go deeper and their floors grow past 20x16. A floor's
## size is now its own layout's; the tiles, the camera's edges and the wrap all follow the floor the party stands on.

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	GameState.game_constants.erase("fire_dragon_cave_floor")


func after_each() -> void:
	GameState.game_constants = _saved.duplicate(true)


func _big_floor(w: int, h: int) -> Array:
	var rows: Array = []
	for y in h:
		var r := ""
		for x in w:
			r += "M" if x == 0 or y == 0 or x == w - 1 or y == h - 1 else "."
		rows.append(r)
	rows[1] = "MD" + rows[1].substr(2)
	rows[h - 2] = rows[h - 2].substr(0, w - 2) + "UM"
	return rows


func _cave() -> DragonCave:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = FireDragonCaveScene.new()
	cave.floor_layouts[2] = _big_floor(28, 20)
	vp.add_child(cave)
	return cave


func _show(cave: DragonCave, f: int) -> void:
	cave.current_floor = f
	cave.tile_map.clear()
	cave._generate_map_for_floor(f)


func test_the_floor_names_what_this_file_drives() -> void:
	var cave := _cave()
	for m in ["floor_size", "map_w", "map_h", "_apply_camera_limits", "_generate_map_for_floor"]:
		assert_true(cave.has_method(m), "DragonCave.%s must exist" % m)
	assert_not_null(cave.camera, "CONTROL: the cave built its camera")


func test_a_larger_floor_lays_its_tiles_and_moves_the_camera_edges() -> void:
	var cave := _cave()
	assert_eq(cave.floor_size(1), Vector2i(20, 16), "CONTROL: an authored 20x16 floor is still 20x16")
	assert_eq(cave.floor_size(2), Vector2i(28, 20), "the grown floor is its own size")
	_show(cave, 2)
	assert_eq(cave.tile_map.get_used_rect().size, Vector2i(28, 20), "every tile of the grown floor is laid")
	assert_eq(cave.camera.limit_right, 28 * cave.TILE_SIZE, "the camera scrolls to its right edge")
	assert_eq(cave.camera.limit_bottom, 20 * cave.TILE_SIZE, "and to its bottom edge")
	_show(cave, 1)
	assert_eq(cave.tile_map.get_used_rect().size, Vector2i(20, 16), "climbing back lays the smaller floor only")
	assert_eq(cave.camera.limit_right, 20 * cave.TILE_SIZE, "and the camera stops at its edge again")


func test_a_wrapping_floor_wraps_at_its_own_edge() -> void:
	var cave := _cave()
	_show(cave, 2)
	assert_eq(cave.map_w(), 28, "the wrap reads the grown floor's width")
	assert_eq(cave.map_h(), 20, "and its height")
