extends GutTest

## struktured 2026-12-01: "the distance I am away from items but can still interact
## w/them on overworld is too high still. like more than a body length away to open
## a treasure."
##
## The press rule is InteractGeometry.in_reach: adjacent (within INTERACT_EDGE_REACH
## of the target's BODY edge) AND facing. A body-length gap must fail; standing on
## the next tile, facing the target, must succeed — including an NPC directly in front.


func _item(at: Vector2, title: String = "Chest") -> Node2D:
	var stub := GDScript.new()
	stub.source_code = "extends Area2D\nfunc interact(_p):\n\tpass\n"
	stub.reload()
	var n: Area2D = stub.new()
	n.name = title
	n.global_position = at
	n.add_to_group("interactables")
	add_child_autofree(n)
	return n


# Code-built stubs have no script file, so GUT cannot print them; compare identity and print names.
func _is(got: Node, want: Node, why: String) -> void:
	assert_true(got == want, "%s: got %s, want %s" % [why, got.name if got else "nothing", want.name])


func test_a_body_length_gap_cannot_open_a_chest() -> void:
	var stand := Vector2(0, 0)
	# Player body bottom at y=16; a 32px ("body length") gap puts the target body top at 48,
	# so the target origin is at 48 + BODY_HALF = 64.
	var chest := _item(Vector2(0, 64), "FarChest")
	assert_gt(InteractGeometry.edge_gap_at(stand, chest), 16.0,
		"setup: a body-length gap is more than half a tile")
	assert_false(InteractGeometry.in_reach_at(stand, Vector2.DOWN, chest),
		"facing a chest a body length away must not open it")


func test_adjacent_and_facing_opens_a_chest() -> void:
	var stand := Vector2(0, 0)
	var chest := _item(Vector2(0, 32), "NearChest")
	assert_eq(InteractGeometry.edge_gap_at(stand, chest), 0.0,
		"tile-adjacent 32px bodies touch at the edge")
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.DOWN, chest),
		"adjacent and facing must succeed")


func test_adjacent_but_facing_away_does_not() -> void:
	var stand := Vector2(0, 0)
	var chest := _item(Vector2(0, 32), "BehindChest")
	assert_false(InteractGeometry.in_reach_at(stand, Vector2.UP, chest),
		"adjacent but facing away must fail")
	assert_false(InteractGeometry.in_reach_at(stand, Vector2.LEFT, chest),
		"facing sideways past a south chest must fail")


func test_npc_directly_in_front_still_talks() -> void:
	var stand := Vector2(0, 0)
	var npc := _item(Vector2(0, 32), "Villager")
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.DOWN, npc),
		"an NPC standing in the tile directly in front must still be talkable")
	# Cardinal neighbours too.
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.RIGHT, _item(Vector2(32, 0), "RightNPC")))
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.LEFT, _item(Vector2(-32, 0), "LeftNPC")))
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.UP, _item(Vector2(0, -32), "NorthNPC")))


func test_half_tile_from_the_edge_is_the_limit() -> void:
	var stand := Vector2(0, 0)
	# Player bottom y=16; gap of exactly 16 puts target top at 32, origin at 48.
	var on_limit := _item(Vector2(0, 48), "LimitChest")
	assert_almost_eq(InteractGeometry.edge_gap_at(stand, on_limit), 16.0, 0.01)
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.DOWN, on_limit),
		"a gap of INTERACT_EDGE_REACH must still succeed")
	var just_past := _item(Vector2(0, 49), "PastChest")
	assert_false(InteractGeometry.in_reach_at(stand, Vector2.DOWN, just_past),
		"one pixel past half a tile must fail")


func test_press_target_agrees_with_in_reach() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var stub := GDScript.new()
	stub.source_code = "extends Area2D\nfunc interact(_p):\n\tpass\n"
	stub.reload()
	var near: Area2D = stub.new()
	near.name = "Near"
	near.position = Vector2(0, 32)
	near.add_to_group("interactables")
	var cs := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = InteractGeometry.CHEST_GRAB_RADIUS_FLAT
	cs.shape = circle
	near.add_child(cs)
	near.collision_layer = InteractGeometry.LAYER_INTERACTABLE
	near.monitorable = true
	vp.add_child(near)
	var far: Area2D = stub.new()
	far.name = "Far"
	far.position = Vector2(0, 64)
	far.add_to_group("interactables")
	var cs2 := CollisionShape2D.new()
	var circle2 := CircleShape2D.new()
	circle2.radius = InteractGeometry.CHEST_GRAB_RADIUS_FLAT
	cs2.shape = circle2
	far.add_child(cs2)
	far.collision_layer = InteractGeometry.LAYER_INTERACTABLE
	far.monitorable = true
	vp.add_child(far)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := vp.world_2d.direct_space_state
	var got: Node = InteractGeometry.press_target_at(Vector2(0, 0), Vector2.DOWN, space, null)
	_is(got, near, "adjacent facing chest must be the press target")
	# The old 40px probe + 40px grab landed on `far` from here (stand+40 is 24px from far, inside r=40).
	# The new rule must not.
	assert_false(InteractGeometry.in_reach_at(Vector2(0, 0), Vector2.DOWN, far))


func _area(at: Vector2, title: String, parent: Node) -> Area2D:
	var stub := GDScript.new()
	stub.source_code = "extends Area2D\nfunc interact(_p):\n\tpass\n"
	stub.reload()
	var n: Area2D = stub.new()
	n.name = title
	n.position = at
	n.add_to_group("interactables")
	var cs := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 48.0
	cs.shape = circle
	n.add_child(cs)
	n.collision_layer = InteractGeometry.LAYER_INTERACTABLE
	n.monitorable = true
	parent.add_child(n)
	return n


func test_when_two_are_in_range_facing_and_closest_wins() -> void:
	## Dungeons use the same OverworldController / press_target path as the overworld.
	## struktured 2026-12-01: a warden beat and a chest fought over one press at the
	## end of the Rat King cave — pick the one being faced, and if both are, the closer.
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 128)
	add_child_autofree(vp)
	var ahead := _area(Vector2(0, 32), "AheadChest", vp)
	var beside := _area(Vector2(32, 0), "BesideWall", vp)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := vp.world_2d.direct_space_state
	var stand := Vector2(0, 0)
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.DOWN, ahead))
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.RIGHT, beside))
	var facing_ahead: Node = InteractGeometry.press_target_at(stand, Vector2.DOWN, space, null)
	_is(facing_ahead, ahead, "facing the chest must press the chest, not the wall beside you")
	var facing_beside: Node = InteractGeometry.press_target_at(stand, Vector2.RIGHT, space, null)
	_is(facing_beside, beside, "facing the wall must press the wall, not the chest in front")
	# Two targets both in the facing cone: the closer one wins. Fresh viewport so the first pair cannot win the tie.
	var vp2 := SubViewport.new()
	vp2.size = Vector2i(128, 128)
	add_child_autofree(vp2)
	var nearer := _area(Vector2(0, 32), "Nearer", vp2)
	var farther := _area(Vector2(0, 48), "Farther", vp2)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space2 := vp2.world_2d.direct_space_state
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.DOWN, nearer))
	assert_true(InteractGeometry.in_reach_at(stand, Vector2.DOWN, farther))
	var got: Node = InteractGeometry.press_target_at(stand, Vector2.DOWN, space2, null)
	_is(got, nearer, "when two targets are both ahead, the closer one must win")


func test_rat_cave_warden_and_chest_do_not_share_a_press() -> void:
	## Placement: the tally wall stays on floor 5's T (11, 9); the chest is at the
	## east end of the heart chamber (16, 10). No stand in the room should be
	## in_reach of both at once, so they cannot fight over a confirm press.
	const TILE := 32.0
	var wall := _item(Vector2(11 * TILE + TILE / 2.0, 9 * TILE), "TallyWall")
	var chest := _item(Vector2(16 * TILE + TILE / 2.0, 10 * TILE + TILE / 2.0), "CaveF5")
	assert_gt(wall.global_position.distance_to(chest.global_position), TILE * 4.0,
		"floor 5 chest must sit more than 4 tiles from the Warden wall")
	var shared := 0
	for y in range(8, 11):
		for x in range(9, 17):
			var stand := Vector2((x + 0.5) * TILE, (y + 0.5) * TILE)
			for facing in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				var w := InteractGeometry.in_reach_at(stand, facing, wall)
				var c := InteractGeometry.in_reach_at(stand, facing, chest)
				if w and c:
					shared += 1
	assert_eq(shared, 0, "no facing from a heart-chamber cell may reach both the Warden wall and the chest")
