extends "res://test/unit/helpers/feet_collider_passages.gd"

## Shared physics probe: test/unit/helpers/feet_collider_passages.gd. Split so the sharded runner can run these in parallel.


func test_the_tightest_gap_is_still_passable_by_the_real_body() -> void:
	## Synthetic control in this file's own instrument: one horizontal and one vertical 1-tile passage.
	var body := StaticBody2D.new()
	_vp.add_child(body)
	for c in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]:
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(T, T)
		cs.shape = rect
		cs.position = Vector2(c) * T + Vector2(T, T) * 0.5
		body.add_child(cs)
	var player := OverworldPlayer.new()
	player.position = Vector2(-T * 1.5, T * 1.5)
	_vp.add_child(player)
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(_solid(player.get_world_2d().direct_space_state, player, Vector2i(1, 0)), "CONTROL: the probe sees a wall cell as solid")
	var d: float = await _drive(player, Vector2i(1, 1), Vector2.RIGHT)
	assert_true(_fits(player, Vector2i(1, 1)), "the real collider fits a 1-tile horizontal passage")
	assert_gt(d, T * 1.5, "the real body walks a 1-tile horizontal passage (moved %.1f px)" % d)
	var old: float = await _old_collider_drive(player, Vector2i(1, 1), Vector2.RIGHT)
	assert_gt(old, T * 1.5, "CONTROL: the old-collider comparison walks it too (moved %.1f px)" % old)
	assert_almost_eq((player.get_node("Collision").shape as CircleShape2D).radius, InteractGeometry.PLAYER_COLLISION_RADIUS, 0.01, "CONTROL: the comparison put #758's collider back")


func test_every_interior_passage_admits_the_body() -> void:
	var rooms := _scripts(INTERIORS, "Interior.gd", "BaseInterior.gd")
	assert_gt(rooms.size(), 25, "CONTROL: the interiors were found (%d)" % rooms.size())
	var r: Dictionary = await _run(rooms)
	assert_gt(int(r["walked"]), 0, "CONTROL: some interior had a 1-tile passage to walk")
	assert_eq(r["stuck"], [], "the feet collider jams in a 1-tile interior passage: %s" % ", ".join(r["stuck"]))


func test_every_village_passage_admits_the_body() -> void:
	var villages := _scripts(VILLAGES, "Village.gd", "BaseVillage.gd")
	assert_gt(villages.size(), 8, "CONTROL: the villages were found (%d)" % villages.size())
	var r: Dictionary = await _run(villages)
	assert_gt(int(r["walked"]), 0, "CONTROL: some village had a 1-tile passage to walk")
	assert_eq(r["stuck"], [], "the feet collider jams in a 1-tile village passage: %s" % ", ".join(r["stuck"]))


func test_every_whispering_cave_passage_admits_the_body() -> void:
	var stuck: Array = []
	var walked := 0
	for f in range(1, 6):
		## restoring_floor keeps the floor we ask for: without it _ready takes GameState's saved cave floor, which other tests leave behind.
		var r: Dictionary = await _run([CAVE], func(s): s.set("current_floor", f); s.set_meta("restoring_floor", true))
		assert_eq(r["floors"], [f], "CONTROL: the cave built the floor this arm asked for")
		assert_eq(r["floors_after"], [f], "CONTROL: the walk judged floor %d alone; no stair moved it to another" % f)
		walked += int(r["walked"])
		for line in r["stuck"]:
			stuck.append("floor %d %s" % [f, line])
	assert_gt(walked, 0, "CONTROL: the cave had a 1-tile passage to walk")
	assert_eq(stuck, [], "the feet collider jams in a 1-tile cave passage: %s" % ", ".join(stuck))
