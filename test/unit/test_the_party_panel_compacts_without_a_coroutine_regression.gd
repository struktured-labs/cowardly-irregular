extends GutTest

## .841-.843 gates: 35-52 engine ERRORs per run, "Resumed function '_compact_party_panel()' after await, but class instance is gone".
## Compaction awaited process_frame in a loop, so a scene freed mid-step resumed dead; it now steps on a frame connection.
## GUT 9.4 cannot see engine errors, so the seat counts that line in this file's own log (as the lunge fix did).

const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")
const UIManager := preload("res://src/battle/BattleUIManager.gd")


## The real (quiet) scene with its own PARTY panel moved so its bottom sits at `bottom_y`. A second "UI" added beside
## the .tscn's is renamed by the engine, so the compaction's UI/PartyStatusPanel lookup reads the real panel either way.
func _scene(bottom_y: float) -> Node:
	var scene = Fixture.build()
	add_child(scene)
	var panel := scene.get_node("UI/PartyStatusPanel") as Control
	panel.position.y = bottom_y - panel.size.y
	scene._ui_manager = UIManager.new(scene)
	scene._party_compacting = false
	return scene


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Frame-signal connections held for the scene with this instance id: names no method, so it reads the same on any build.
func _frame_links_to(id: int) -> int:
	var n := 0
	for c in get_tree().process_frame.get_connections():
		if (c["callable"] as Callable).get_object_id() == id:
			n += 1
	return n


func test_control_an_overrunning_panel_drops_every_tier_and_stops() -> void:
	var scene := _scene(get_viewport().get_visible_rect().size.y + 200.0)
	scene._compact_party_panel()
	assert_true(scene._party_compacting, "CONTROL: compaction started")
	await _frames(12)
	assert_eq(scene._ui_manager.party_compact_tier, UIManager.PARTY_COMPACT_TIERS.size(), "an overrun panel drops one tier per settled layout until none is left")
	assert_false(scene._party_compacting, "and compaction ends when nothing is left to drop")
	assert_eq(_frame_links_to(scene.get_instance_id()), 0, "and lets go of the frame signal")
	scene.free()


func test_control_a_panel_that_fits_drops_nothing() -> void:
	var scene := _scene(100.0)
	scene._compact_party_panel()
	await _frames(6)
	assert_eq(scene._ui_manager.party_compact_tier, 0, "a panel inside its floor keeps every row")
	assert_false(scene._party_compacting, "and compaction ends")
	scene.free()


func test_a_scene_freed_mid_compaction_leaves_nothing_to_resume() -> void:
	var scene := _scene(get_viewport().get_visible_rect().size.y + 200.0)
	var id := scene.get_instance_id()
	scene._compact_party_panel()
	await _frames(1)
	assert_true(scene._party_compacting, "CONTROL: the scene is freed while a step is still waiting")
	## queue_free, as GUT's autofree does at a test's end: that is the shape every gate line followed.
	scene.queue_free()
	await _frames(6)
	assert_false(is_instance_valid(instance_from_id(id)), "CONTROL: the scene is gone")
	assert_eq(_frame_links_to(id), 0, "a freed scene must leave no compaction step on the tree's frame signal")


func test_a_scene_leaving_the_tree_mid_compaction_stops_it() -> void:
	var scene := _scene(get_viewport().get_visible_rect().size.y + 200.0)
	scene._compact_party_panel()
	remove_child(scene)
	await _frames(4)
	assert_false(scene._party_compacting, "a scene taken out of the tree ends its compaction")
	assert_eq(_frame_links_to(scene.get_instance_id()), 0, "and lets go of the frame signal")
	scene.free()
