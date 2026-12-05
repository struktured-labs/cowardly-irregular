extends GutTest

## cowir-sprites 29752: prop_art `signpost_medieval` (24x64, T1) shipped 2026-11-01 and nothing loaded it, so every W1 sign
## stayed the procedural 32x32 post. A Signpost now draws its world's prop_art when there is one, keeps the painted post
## where there is none, and its text stands above the taller drawing rather than across it.

func _sign(world: String) -> Signpost:
	var s := Signpost.new()
	s.sign_text = "← Harmonia Village"
	s.art_world = world
	add_child_autofree(s)
	return s


func test_the_floor_names_what_this_file_drives() -> void:
	var s := Signpost.new()
	assert_true(s.has_method("art_entry"), "Signpost.art_entry must exist")
	assert_true("art_world" in s, "Signpost.art_world must exist")
	s.free()
	assert_false(VillageProp.prop_art_entry("signpost", "medieval").is_empty(), "CONTROL: the manifest has a drawn medieval sign on disk")


func test_a_medieval_sign_draws_its_manifest_art() -> void:
	var s := _sign("medieval")
	var spr := s.get_node("Sprite") as Sprite2D
	assert_eq(spr.texture.resource_path, str(VillageProp.prop_art_entry("signpost", "medieval")["path"]), "the W1 sign is the drawn one")
	assert_eq(spr.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "drawn crisp")
	var bottom: float = spr.position.y + spr.offset.y + spr.texture.get_height() / 2.0
	assert_almost_eq(bottom, Signpost.TILE_SIZE / 2.0, 0.5, "and it stands on its tile's bottom edge, growing upward")


func test_a_world_without_a_drawn_sign_keeps_the_painted_post() -> void:
	var s := _sign("abstract")
	var spr := s.get_node("Sprite") as Sprite2D
	assert_eq(spr.texture.resource_path, "", "no prop_art for abstract: the procedural post stays")
	assert_eq(spr.texture.get_size(), Vector2(Signpost.TILE_SIZE, Signpost.TILE_SIZE), "at its one-tile size")


func test_the_text_stands_above_the_drawn_sign() -> void:
	var s := _sign("medieval")
	await get_tree().process_frame
	await get_tree().process_frame
	s._layout_flat()
	var spr := s.get_node("Sprite") as Sprite2D
	var art_top: float = spr.position.y + spr.offset.y - spr.texture.get_height() / 2.0
	var l: Label = s._label
	assert_lte(l.position.y + l.get_minimum_size().y, art_top + 0.5, "the sign's words end above its drawn board, not across it")
