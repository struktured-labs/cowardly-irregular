extends GutTest

## Harmonia stands on the west edge of World 1, so half of a New Game's first screen was the bare sky past the last tile.
## Woods, mountains, sea or sand now go on past every edge. Only to look at: nobody can walk there, and nothing lives there.

const OverworldSceneScript := preload("res://src/exploration/OverworldScene.gd")
const T := 32

var _scene: Node2D = null


func before_each() -> void:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	_scene = OverworldSceneScript.new()
	vp.add_child(_scene)
	await get_tree().physics_frame


func after_each() -> void:
	Mode7Overlay.is_active = false


func test_the_camera_never_sees_past_the_painted_land() -> void:
	assert_true(_scene.mode7_enabled, "control: World 1 is a Mode 7 map")
	var half: Vector2 = Vector2(1280, 720) / _scene.camera.zoom / 2.0 + Vector2(0, absf(_scene.camera.offset.y))
	var w: int = _scene.MAP_WIDTH
	var h: int = _scene.MAP_HEIGHT
	for at in [Vector2(0, 53), Vector2(w - 1, 70), Vector2(100, 0), Vector2(100, h - 1), Vector2(0, 0), Vector2(w - 1, h - 1)]:
		var centre: Vector2 = (at + Vector2(0.5, 0.5)) * T
		var bare := 0
		for y in range(int(floor((centre.y - half.y) / T)), int(floor((centre.y + half.y) / T)) + 1):
			for x in range(int(floor((centre.x - half.x) / T)), int(floor((centre.x + half.x) / T)) + 1):
				bare += int(_scene.tile_map.get_cell_source_id(Vector2i(x, y)) == -1)
		assert_eq(bare, 0, "standing at %s the camera shows %d bare cells" % [str(at), bare])


func test_the_edge_goes_on_as_what_it_is() -> void:
	var rows := {"~": 0, "s": 0, "g": 0}
	for y in _scene.MAP_HEIGHT:
		var edge: String = _scene.biome_char_at(0, y)
		var near: String = _scene.past_edge_char(-1, y)
		if edge == "~" or edge == "s":
			assert_eq(near, edge, "row %d: sea stays sea and sand stays sand" % y)
			rows[edge] += 1
		elif edge == "g":
			assert_eq(near, "F", "row %d: grass runs into woods" % y)
			assert_eq(_scene.past_edge_char(-20, y), "M", "row %d: with mountains behind them" % y)
			rows["g"] += 1
	for k in rows:
		assert_gt(rows[k], 0, "control: the west edge has some '%s'" % k)


func test_nobody_can_stand_past_the_edge() -> void:
	assert_false(_scene.walker_can_stand(Vector2(-2 * T, 53 * T)), "no roamer or villager walks out there")
	var clone: TileMapLayer = _scene.get_node_or_null("TileMapCollision")
	assert_not_null(clone, "control: the collider copy exists")
	if clone != null:
		assert_eq(clone.get_cell_source_id(Vector2i(-2, 53)), -1, "the painted land adds no colliders")
	var q := PhysicsRayQueryParameters2D.create(Vector2(3 * T, 53.5 * T), Vector2(-6 * T, 53.5 * T))
	var hit: Dictionary = _scene.get_world_2d().direct_space_state.intersect_ray(q)
	assert_false(hit.is_empty(), "and the wall at the map's edge still stops the player")
