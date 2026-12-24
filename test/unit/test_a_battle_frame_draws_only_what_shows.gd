extends GutTest
## Android TV ran battles slow (cowir-main 37305): each backdrop layer drew a full screen though most are a strip, and every battler's flash shader did its dissolve math at rest.

const BB := preload("res://src/battle/BattleBackground.gd")
const SHADER := "res://src/shaders/battle_sprite_flash.gdshader"

var _bg: Control = null


func after_each() -> void:
	if _bg and is_instance_valid(_bg):
		_bg.free()
	_bg = null


func _root_for(terrain: int, source: String) -> Control:
	if _bg and is_instance_valid(_bg):
		_bg.free()
	_bg = BB.new()
	add_child(_bg)
	_bg.size = Vector2(1280, 720)
	_bg.backdrop_source = source
	_bg.current_terrain = terrain
	_bg._draw_background_immediate()
	return _bg.get_node_or_null("LayeredBackdrop")


func _cases() -> Array:
	return [[BB.TerrainType.PLAINS, "overworld"], [BB.TerrainType.FOREST, "eldertree_village"],
		[BB.TerrainType.CAVE, "whispering_cave"], [BB.TerrainType.VILLAGE, "harmonia_village"]]


func _used(sp: Sprite2D) -> Rect2:
	var img: Image = sp.texture.get_image()
	if img.is_compressed():
		img.decompress()
	return Rect2(img.get_used_rect())


func test_no_layer_draws_its_clear_rows() -> void:
	var judged := 0
	var authored := 0
	for c in _cases():
		var root := _root_for(c[0], c[1])
		assert_not_null(root, "FLOOR: %s builds a layered backdrop" % c[1])
		if root == null:
			continue
		authored += BB.load_layer_spec(BB.layered_folder_for(c[0], c[1])).get("layers", []).filter(BB.layer_is_revealed).size()
		for sp in root.get_children():
			var used := _used(sp)
			assert_true(sp.region_enabled, "%s draws a region, not the whole sheet" % sp.texture.resource_path)
			assert_eq(sp.region_rect.position.y, used.position.y, "%s starts at its first drawn row" % sp.texture.resource_path)
			assert_eq(sp.region_rect.size.y, used.size.y, "%s stops at its last drawn row" % sp.texture.resource_path)
			judged += 1
	assert_gte(authored, 12, "CONTROL: the four W1 backdrops still have layers to judge (%d)" % authored)
	assert_eq(judged, authored, "CONTROL: every revealed layer of the four was judged (%d of %d)" % [judged, authored])


func test_the_crop_loses_no_pixel_and_keeps_its_place() -> void:
	for c in _cases():
		var root := _root_for(c[0], c[1])
		if root == null:
			continue
		var origin: Vector2 = (root.get_child(0) as Sprite2D).position - (root.get_child(0) as Sprite2D).region_rect.position * _bg._layered_scale
		for sp in root.get_children():
			var used := _used(sp)
			var r: Rect2 = sp.region_rect
			assert_true(r.position.y <= used.position.y and r.end.y >= used.end.y, "%s keeps every drawn row" % sp.texture.resource_path)
			if sp.hframes == 1 and sp.texture_repeat != CanvasItem.TEXTURE_REPEAT_ENABLED:
				assert_true(r.encloses(used), "%s keeps every drawn pixel" % sp.texture.resource_path)
			var at: Vector2 = origin + Vector2(r.position.x if sp.hframes == 1 and sp.texture_repeat != CanvasItem.TEXTURE_REPEAT_ENABLED else 0.0, r.position.y) * _bg._layered_scale
			assert_eq(sp.position, at, "%s draws where the uncropped layer drew it" % sp.texture.resource_path)


func test_a_resting_battler_skips_the_flash_math() -> void:
	var src := FileAccess.get_file_as_string(SHADER)
	assert_ne(src, "", "FLOOR: the flash shader reads")
	var gate_d := src.find("if (dissolve_amount > 0.0)")
	var gate_f := src.find("if (flash_amount > 0.0)")
	assert_gt(gate_d, -1, "the dissolve is gated on dissolve_amount")
	assert_gt(gate_f, -1, "the flash mix is gated on flash_amount")
	var hash_call := src.find("hash21(floor(")
	assert_gt(hash_call, gate_d, "the per-pixel hash runs only inside the dissolve gate")
	assert_eq(src.count("hash21(floor("), 1, "and nowhere else")
