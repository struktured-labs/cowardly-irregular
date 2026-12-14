extends GutTest

## Mode7Overlay's billboard pass read a list nothing filled (register_billboard was removed as dead in c9b57d6f6), so on the
## Mode 7 map no sign or chest was drawn: only their labels showed. Members of BILLBOARD_GROUP now stand upright where the
## shader puts their ground, shifted with the drawn player so a prop at his feet draws at his feet.

const VP := Vector2(1280, 720)


func after_each() -> void:
	Mode7Overlay.is_active = false


func test_the_floor_names_what_this_file_drives() -> void:
	var o := Mode7Overlay.new()
	for m in ["_update_billboards", "ground_to_screen", "flat_row_for"]:
		assert_true(o.has_method(m), "Mode7Overlay.%s must exist" % m)
	o.free()
	assert_ne(str(Mode7Overlay.BILLBOARD_GROUP), "", "Mode7Overlay.BILLBOARD_GROUP must exist")


func test_the_projection_inverts_the_shaders_ground_mapping() -> void:
	var src := FileAccess.get_file_as_string("res://src/shaders/mode7.gdshader")
	for line in ["float x_width = near_scale / h;", "float sy = ground_y + near_scale * log(max(h, 0.001));", "float sx = (uv.x - 0.5) * x_width * planet + 0.5;"]:
		assert_true(src.contains(line), "CONTROL: the shader still maps ground this way: %s" % line)
	for fy in [0.1, 0.3, 0.45, 0.5, 0.52]:
		for fx in [0.2, 0.5, 0.8]:
			var g := Mode7Overlay.ground_to_screen(Vector2(fx, fy), 0.55, 0.52, 0.0, 0.003)
			var h: float = g.y
			var back_y: float = 0.52 + 0.55 * log(h)
			var x_width: float = 0.55 / h
			var back_x: float = (g.x - 0.5) * x_width * (1.0 - 0.003 * (1.0 - h) * (1.0 - h)) + 0.5
			assert_almost_eq(back_y, fy, 0.0001, "the shader samples row %.2f where the sign is drawn" % fy)
			assert_almost_eq(back_x, fx, 0.0001, "and column %.2f" % fx)
			assert_almost_eq(Mode7Overlay.flat_row_for(g.y, 0.55, 0.52, 0.0), fy, 0.0001, "flat_row_for is its inverse")


## A Mode 7 field as the overlay leaves it, with the player's camera centred on him.
func _field() -> Dictionary:
	var vp := SubViewport.new()
	vp.size = Vector2i(VP)
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var player := Node2D.new()
	player.global_position = Vector2(2000, 2000)
	vp.add_child(player)
	var cam := Camera2D.new()
	player.add_child(cam)
	cam.make_current()
	var o := Mode7Overlay.new()
	vp.add_child(o)
	o._player_ref = player
	var layer := CanvasLayer.new()
	vp.add_child(layer)
	o._player_overlay_layer = layer
	var drawn := Sprite2D.new()
	drawn.position = Vector2(VP.x * 0.5, VP.y * 0.75)
	drawn.z_index = 100
	layer.add_child(drawn)
	o._player_overlay_sprite = drawn
	Mode7Overlay.is_active = true
	return {"vp": vp, "player": player, "o": o, "drawn": drawn}


func _sign_at(f: Dictionary, world: Vector2) -> Signpost:
	var s := Signpost.new()
	s.sign_text = "→ Ironhaven Village"
	s.global_position = world
	f["vp"].add_child(s)
	return s


func test_a_sign_ahead_of_the_player_stands_drawn_above_him() -> void:
	var f := _field()
	var s := _sign_at(f, f["player"].global_position + Vector2(0, -260))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(s.is_in_group(Mode7Overlay.BILLBOARD_GROUP), "a sign joins the billboard group")
	f["o"]._update_billboards()
	var bb: Sprite2D = f["o"]._billboard_sprites.get(s.get_instance_id())
	assert_not_null(bb, "the sign ahead is drawn on the overlay")
	if bb == null:
		return
	var feet_y: float = f["drawn"].position.y + f["o"].player_display_size * 0.5
	assert_true(bb.visible, "and shown")
	assert_lt(bb.position.y, feet_y - 10.0, "it stands farther up the screen than the player's feet (%.1f vs %.1f)" % [bb.position.y, feet_y])
	assert_gt(bb.position.y, VP.y * f["o"].horizon_band, "and below the haze, on the ground")
	assert_almost_eq(bb.position.x, VP.x * 0.5, 2.0, "straight ahead of him")
	assert_lt(bb.z_index, f["drawn"].z_index, "drawn behind the player")
	assert_false(s.get_node("Sprite").visible, "and the warped world sprite is hidden")


func test_a_sign_at_the_players_feet_draws_at_his_feet() -> void:
	var f := _field()
	var s := _sign_at(f, f["player"].global_position)
	await get_tree().process_frame
	await get_tree().process_frame
	f["o"]._update_billboards()
	var bb: Sprite2D = f["o"]._billboard_sprites.get(s.get_instance_id())
	assert_not_null(bb, "a sign on the player's own tile is drawn")
	if bb == null:
		return
	var feet_y: float = f["drawn"].position.y + f["o"].player_display_size * 0.5
	var spr: Sprite2D = s.get_node("Sprite")
	var tex_h: float = spr.texture.get_height()
	var base_off: float = spr.offset.y + tex_h * 0.5
	var g := Mode7Overlay.ground_to_screen(Vector2(0.5, 0.5 + base_off / VP.y - (0.5 - Mode7Overlay.flat_row_for(feet_y / VP.y, f["o"].near_scale, f["o"].ground_y, f["o"].horizon))), f["o"].near_scale, f["o"].ground_y, f["o"].horizon, f["o"].curvature)
	assert_almost_eq(bb.position.y, g.y * VP.y, 1.0, "its base lands where the shader draws the ground under it")
	assert_almost_eq(Mode7Overlay.ground_to_screen(Vector2(0.5, Mode7Overlay.flat_row_for(feet_y / VP.y, f["o"].near_scale, f["o"].ground_y, f["o"].horizon)), f["o"].near_scale, f["o"].ground_y, f["o"].horizon, f["o"].curvature).y * VP.y, feet_y, 0.5, "CONTROL: the player's own spot maps to his drawn feet")


func test_a_sign_behind_the_camera_is_not_drawn() -> void:
	var f := _field()
	var s := _sign_at(f, f["player"].global_position + Vector2(0, 300))
	await get_tree().process_frame
	await get_tree().process_frame
	f["o"]._update_billboards()
	var bb: Sprite2D = f["o"]._billboard_sprites.get(s.get_instance_id())
	assert_true(bb == null or not bb.visible, "a sign south of the camera draws nothing on the overlay")


func test_a_chest_joins_too() -> void:
	var c := TreasureChest.new()
	c.chest_id = "test_mode7_billboard_chest"
	add_child_autofree(c)
	assert_true(c.is_in_group(Mode7Overlay.BILLBOARD_GROUP), "a treasure chest is drawn on the Mode 7 map too")


func test_a_lagging_camera_does_not_slide_a_sign_off_its_ground() -> void:
	var f := _field()
	var s := _sign_at(f, f["player"].global_position + Vector2(0, -260))
	await get_tree().process_frame
	await get_tree().process_frame
	f["o"]._update_billboards()
	var bb: Sprite2D = f["o"]._billboard_sprites.get(s.get_instance_id())
	assert_not_null(bb, "CONTROL: the sign ahead is drawn")
	if bb == null:
		return
	var before: Vector2 = bb.position
	var canvas_before: Vector2 = s.get_global_transform_with_canvas().origin
	f["player"].global_position += Vector2(0, -40)
	f["o"]._update_billboards()
	assert_eq(s.get_global_transform_with_canvas().origin, canvas_before, "CONTROL: the camera has not caught up, so the ground under the sign has not moved")
	assert_almost_eq(bb.position.y, before.y, 0.5, "the sign stays on the ground the camera still shows (%.1f vs %.1f)" % [bb.position.y, before.y])
