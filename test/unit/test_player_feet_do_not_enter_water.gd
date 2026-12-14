extends GutTest

## struktured 2026-12-01: "char can walk into water slightly etc"
##
## The 32px sprite is centered on the CharacterBody origin, so visual feet sit at
## local y=+16. A 4px collider at the origin let those feet wade into water. The
## shipped collider is now feet-based. Feet may overlap water by at most a couple
## of pixels, and a 1-tile corridor must stay walkable.


func _tileset_land_and_solid() -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(32, 32)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	ts.set_physics_layer_collision_mask(0, 1)
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, 32, 32), Color(0.2, 0.7, 0.2))
	img.fill_rect(Rect2i(32, 0, 32, 32), Color(0.15, 0.35, 0.75))
	var atlas := TileSetAtlasSource.new()
	atlas.texture = ImageTexture.create_from_image(img)
	atlas.texture_region_size = Vector2i(32, 32)
	atlas.create_tile(Vector2i(0, 0))
	atlas.create_tile(Vector2i(1, 0))
	## Attach first: a tile only takes a collision polygon once its atlas knows the tileset's physics layer.
	ts.add_source(atlas)
	var td := atlas.get_tile_data(Vector2i(1, 0), 0)
	var half := 16.0
	td.add_collision_polygon(0)
	td.set_collision_polygon_points(0, 0, PackedVector2Array([
		Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)
	]))
	return ts


func _layer_with(cells: Dictionary) -> TileMapLayer:
	## cells: Vector2i -> atlas x (0 land, 1 solid/water)
	var layer := TileMapLayer.new()
	layer.tile_set = _tileset_land_and_solid()
	layer.collision_enabled = true
	for cell in cells:
		layer.set_cell(cell, 0, Vector2i(int(cells[cell]), 0))
	return layer


func _hits_at(vp: SubViewport, at: Vector2) -> int:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = at
	return vp.world_2d.direct_space_state.intersect_point(q).size()


func _player_in(vp: SubViewport, at: Vector2) -> OverworldPlayer:
	var player := OverworldPlayer.new()
	player.position = at
	vp.add_child(player)
	player.set_physics_process(false)
	return player


func test_shipped_collider_is_feet_based() -> void:
	var player := OverworldPlayer.new()
	add_child_autofree(player)
	await get_tree().process_frame
	var cs: CollisionShape2D = player.get_node_or_null("Collision")
	assert_not_null(cs, "OverworldPlayer must expose a Collision shape")
	assert_almost_eq((cs.shape as CircleShape2D).radius, InteractGeometry.PLAYER_COLLISION_RADIUS, 0.01)
	assert_eq(cs.position, InteractGeometry.PLAYER_COLLISION_OFFSET)
	var bottom: float = cs.position.y + (cs.shape as CircleShape2D).radius
	var feet: float = InteractGeometry.PLAYER_VISUAL_FEET_OFFSET.y
	assert_lte(feet - bottom, 2.0, "collider bottom must sit within 2px of the visual feet")
	assert_gt(feet - bottom, -0.5, "collider must not hang past the visual feet")


func test_feet_cannot_overlap_water_by_more_than_a_couple_of_pixels() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 256)
	add_child_autofree(vp)
	# Land in rows 0-3 (y 0..128); water starts at y=128 (row 4).
	var cells := {}
	for x in range(0, 4):
		for y in range(0, 8):
			cells[Vector2i(x, y)] = 1 if y >= 4 else 0
	vp.add_child(_layer_with(cells))
	await get_tree().physics_frame
	assert_gt(_hits_at(vp, Vector2(48, 150)), 0, "CONTROL: the water tiles are solid in this fixture")
	# Start on row 2 (centre y=80) so the visual feet begin 32px north of the water, then walk south.
	var player := _player_in(vp, Vector2(48, 80))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var start_feet: float = player.global_position.y + InteractGeometry.PLAYER_VISUAL_FEET_OFFSET.y
	for _i in range(40):
		player.velocity = Vector2(0, 220)
		player.move_and_slide()
		await get_tree().physics_frame
	var feet_y: float = player.global_position.y + InteractGeometry.PLAYER_VISUAL_FEET_OFFSET.y
	var water_top := 128.0
	assert_gt(feet_y, start_feet + 8.0,
		"player never walked toward the water (feet_y=%.2f, start=%.2f)" % [feet_y, start_feet])
	assert_lte(feet_y, water_top + 2.25,
		"visual feet overlap water by more than 2px (feet_y=%.2f, water_top=%.1f)" % [feet_y, water_top])
	assert_gt(feet_y, water_top - 12.0,
		"stopped too far from the shore — feet_y=%.2f" % feet_y)


func test_a_one_tile_corridor_is_still_walkable() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(160, 320)
	add_child_autofree(vp)
	# Col 0 and 2 are walls; col 1 is a 32px corridor of land.
	var cells := {}
	for y in range(0, 10):
		cells[Vector2i(0, y)] = 1
		cells[Vector2i(1, y)] = 0
		cells[Vector2i(2, y)] = 1
	vp.add_child(_layer_with(cells))
	await get_tree().physics_frame
	assert_gt(_hits_at(vp, Vector2(16, 100)), 0, "CONTROL: the corridor walls are solid in this fixture")
	var player := _player_in(vp, Vector2(48, 16))  # centre of col 1, top
	await get_tree().physics_frame
	await get_tree().physics_frame
	var start_y: float = player.global_position.y
	for _i in range(50):
		player.velocity = Vector2(0, 220)
		player.move_and_slide()
		await get_tree().physics_frame
	assert_gt(player.global_position.y - start_y, 120.0,
		"player must walk the 1-tile corridor (moved only %.1f px)" % (player.global_position.y - start_y))
	assert_lt(absf(player.global_position.x - 48.0), 8.0,
		"corridor walk must stay in the open column")
