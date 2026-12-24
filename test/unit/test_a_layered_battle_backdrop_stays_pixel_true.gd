extends GutTest
## The layered W1 plains backdrop (cowir-main 35258): whole-number scale, nearest filter, 15-bit colours, drifting clouds, swaying grass.

const BB := preload("res://src/battle/BattleBackground.gd")
const PLAINS_DIR := "res://assets/battle_backdrops/layered/w1_plains/"

var _bg: Control = null


func after_each() -> void:
	if _bg and is_instance_valid(_bg):
		_bg.free()
	_bg = null


func _spec() -> Dictionary:
	var spec: Dictionary = BB.load_layer_spec(PLAINS_DIR)
	assert_false(spec.is_empty(), "FLOOR: %slayers.json loads" % PLAINS_DIR)
	return spec


func test_the_scale_is_a_whole_number_that_covers_the_screen() -> void:
	var native := Vector2(320, 180)
	assert_eq(BB.integer_cover_scale(native, Vector2(1280, 720)), 4, "1280x720 is exactly 4x")
	assert_eq(BB.integer_cover_scale(native, Vector2(1920, 1080)), 6, "1080p is exactly 6x")
	assert_eq(BB.integer_cover_scale(native, Vector2(1366, 768)), 5, "an odd laptop size rounds UP so nothing shows at the edge")
	for vp in [Vector2(1280, 720), Vector2(1366, 768), Vector2(1600, 900), Vector2(800, 600)]:
		var s: int = BB.integer_cover_scale(native, vp)
		assert_true(native.x * s >= vp.x and native.y * s >= vp.y, "%s covers %s at %dx" % [native, vp, s])


func test_every_layer_is_snes_true() -> void:
	## Each pixel of every layered backdrop sits on the SNES 15-bit grid (multiples of 8) and is fully opaque or fully clear.
	var folders: Array = BB.all_layered_folders()
	assert_gt(folders.size(), 1, "FLOOR: more than one terrain has a layered backdrop (%s)" % str(folders))
	for folder in folders:
		_judge_folder(str(folder))


func _judge_folder(folder: String) -> void:
	var spec: Dictionary = BB.load_layer_spec(folder)
	assert_false(spec.is_empty(), "%slayers.json loads" % folder)
	if spec.is_empty():
		return
	var w := int(spec["size"][0])
	var h := int(spec["size"][1])
	var checked := 0
	for layer in spec.get("layers", []):
		var path: String = folder + str(layer["texture"])
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		assert_not_null(img, "%s loads" % path)
		if img == null:
			continue
		assert_eq(img.get_size(), Vector2i(w * int(layer.get("frames", 1)), h), "%s is native size, one cell per frame" % path)
		var off_grid := 0
		var half_alpha := 0
		for y in range(0, img.get_height(), 3):
			for x in range(0, img.get_width(), 3):
				var c := img.get_pixel(x, y)
				var a8 := int(round(c.a * 255.0))
				if a8 != 0 and a8 != 255:
					half_alpha += 1
				if a8 == 255:
					for v in [c.r8, c.g8, c.b8]:
						if v % 8 != 0:
							off_grid += 1
		assert_eq(off_grid, 0, "%s: every colour is on the 15-bit grid" % path)
		assert_eq(half_alpha, 0, "%s: no half-transparent pixels" % path)
		checked += 1
	assert_eq(checked, spec.get("layers", []).size(), "CONTROL: every layer of %s was read" % folder)


func _plains_background() -> Control:
	_bg = BB.new()
	add_child(_bg)
	_bg.size = Vector2(1280, 720)
	_bg.current_terrain = BB.TerrainType.PLAINS
	_bg._draw_background_immediate()
	return _bg


func test_a_plains_battle_draws_the_layers_whole_and_nearest() -> void:
	var bg := _plains_background()
	var root: Control = bg.get_node_or_null("LayeredBackdrop")
	assert_not_null(root, "a PLAINS battle builds the layered backdrop")
	if root == null:
		return
	assert_eq(root.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "nearest filtering, no smoothing")
	var sprites := root.get_children()
	assert_eq(sprites.size(), _spec()["layers"].size(), "one sprite per layer, in layers.json order")
	for sp in sprites:
		assert_eq(sp.scale.x, floorf(sp.scale.x), "%s draws at a whole-number scale" % sp.texture.resource_path)
		assert_eq(sp.scale.x, sp.scale.y, "square pixels")
		assert_eq(sp.position, sp.position.floor(), "it sits on whole screen pixels")


func test_the_clouds_drift_in_whole_pixels_and_the_grass_sways() -> void:
	var bg := _plains_background()
	var root: Control = bg.get_node_or_null("LayeredBackdrop")
	assert_not_null(root, "FLOOR: the layered backdrop was built")
	if root == null:
		return
	var clouds: Sprite2D = null
	var grass: Sprite2D = null
	for sp in root.get_children():
		if sp.texture_repeat == CanvasItem.TEXTURE_REPEAT_ENABLED:
			clouds = sp
		elif sp.hframes > 1:
			grass = sp
	assert_not_null(clouds, "a drifting layer exists")
	assert_not_null(grass, "a framed layer exists")
	if clouds == null or grass == null:
		return
	var x0 := clouds.region_rect.position.x
	var f0 := grass.frame
	bg._process(1.5)
	assert_ne(clouds.region_rect.position.x, x0, "the clouds moved")
	assert_eq(clouds.region_rect.position.x, floorf(clouds.region_rect.position.x), "by whole native pixels")
	assert_ne(grass.frame, f0, "the grass stepped to another frame")


func test_the_w1_forest_draws_its_own_layers() -> void:
	## W1's overworld forest zone and Eldertree: the places the forest was drawn for.
	for source in ["overworld", "eldertree_village", "eldertree_hollow", "eldertree_grafting_house"]:
		var root := _layered_root_for(BB.TerrainType.FOREST, source)
		assert_not_null(root, "a FOREST battle from %s builds the layered backdrop" % source)
		if root == null:
			continue
		var folder := BB.layered_folder_for(BB.TerrainType.FOREST, source)
		assert_eq(root.get_child_count(), BB.load_layer_spec(folder).get("layers", []).size(), "one sprite per forest layer (%s)" % source)
		assert_true((root.get_child(0) as Sprite2D).texture.resource_path.contains("w1_forest"), "and they are the forest's (%s)" % source)


func test_w2s_park_keeps_its_old_forest() -> void:
	## W2's Suburban park sends "forest" too; the W1 forest was not drawn for it.
	for source in ["suburban_overworld", ""]:
		assert_null(_layered_root_for(BB.TerrainType.FOREST, source), "a FOREST battle from '%s' keeps battle_forest.png" % source)
	assert_true(BB.layered_folder_for(BB.TerrainType.FOREST, "eldertree_village").contains("w1_forest"), "CONTROL: the W1 forest is still layered")


func test_the_w1_cave_draws_its_own_layers() -> void:
	## Whispering Cave, the Backwards Warren and the Rat King's fight: the three W1 places the cave was drawn for.
	for source in ["whispering_cave", "backwards_warren", "cave_rat_king"]:
		var root := _layered_root_for(BB.TerrainType.CAVE, source)
		assert_not_null(root, "a CAVE battle from %s builds the layered backdrop" % source)
		if root == null:
			continue
		var folder := BB.layered_folder_for(BB.TerrainType.CAVE, source)
		assert_eq(root.get_child_count(), BB.load_layer_spec(folder).get("layers", []).size(), "one sprite per cave layer (%s)" % source)
		assert_true((root.get_child(0) as Sprite2D).texture.resource_path.contains("w1_cave"), "and they are the cave's (%s)" % source)


func test_every_other_cave_keeps_its_old_backdrop() -> void:
	## CAVE also covers the dragon caves, W2's Suburban Underground, the dungeon fallback and two dragon fights: none was redrawn.
	var others := ["lightning_dragon", "shadow_dragon", "ice_dragon_cave", "shadow_dragon_cave", "lightning_dragon_cave",
		"fire_dragon_cave", "suburban_underground", "contrarian_depths", ""]
	for source in others:
		var root := _layered_root_for(BB.TerrainType.CAVE, source)
		assert_null(root, "a CAVE battle from '%s' keeps the old backdrop" % source)
	assert_true(BB.layered_folder_for(BB.TerrainType.CAVE, "whispering_cave").contains("w1_cave"), "CONTROL: the W1 cave is still layered")


func test_harmonia_draws_its_own_layers() -> void:
	## Harmonia's square and its four rooms: the place the town backdrop was drawn for.
	for source in ["harmonia_village", "tavern_interior", "harmonia_chapel", "harmonia_library", "harmonia_cartographer"]:
		var root := _layered_root_for(BB.TerrainType.VILLAGE, source)
		assert_not_null(root, "a VILLAGE battle from %s builds the layered backdrop" % source)
		if root == null:
			continue
		var folder := BB.layered_folder_for(BB.TerrainType.VILLAGE, source)
		assert_eq(root.get_child_count(), BB.load_layer_spec(folder).get("layers", []).filter(BB.layer_is_revealed).size(), "one sprite per town layer the story has revealed (%s)" % source)
		assert_true((root.get_child(0) as Sprite2D).texture.resource_path.contains("w1_harmonia"), "and they are Harmonia's (%s)" % source)


func test_every_other_village_keeps_its_old_backdrop() -> void:
	## VILLAGE also covers Castle Harmonia and the village/town/castle map-id fallbacks: none was redrawn.
	for source in ["castle_harmonia", "some_town", "castle_somewhere", ""]:
		assert_null(_layered_root_for(BB.TerrainType.VILLAGE, source), "a VILLAGE battle from '%s' keeps battle_village.png" % source)
	assert_true(BB.layered_folder_for(BB.TerrainType.VILLAGE, "harmonia_village").contains("w1_harmonia"), "CONTROL: Harmonia is still layered")


func _layered_root_for(terrain: int, source: String) -> Control:
	if _bg and is_instance_valid(_bg):
		_bg.free()
	_bg = BB.new()
	add_child(_bg)
	_bg.size = Vector2(1280, 720)
	_bg.backdrop_source = source
	_bg.current_terrain = terrain
	_bg._draw_background_immediate()
	return _bg.get_node_or_null("LayeredBackdrop")


func test_another_terrain_keeps_its_own_backdrop() -> void:
	## CONTROL: only terrains with a layered folder take this path.
	_bg = BB.new()
	add_child(_bg)
	_bg.size = Vector2(1280, 720)
	_bg.current_terrain = BB.TerrainType.COAST
	_bg._draw_background_immediate()
	assert_null(_bg.get_node_or_null("LayeredBackdrop"), "COAST still draws its painted backdrop")
