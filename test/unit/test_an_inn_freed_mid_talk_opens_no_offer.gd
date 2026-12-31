extends GutTest

## The inn freed while the innkeeper is still talking: her talk ends during the free, and her end-of-talk used to open the
## rest offer, adding its box to a room that was leaving ("Parent node is busy setting up children" + 4 orphans, every gate).

const INN := "res://src/maps/interiors/InnInterior.gd"

var _gold: int


func before_each() -> void:
	_gold = GameState.party_gold
	GameState.party_gold = 500
	InputLockManager.pop_all()


func after_each() -> void:
	GameState.party_gold = _gold
	InputLockManager.pop_all()


func _talking_inn() -> Node2D:
	var inn: Node2D = load(INN).new()
	add_child(inn)
	await get_tree().process_frame
	inn._keeper_npc._start_dialogue()
	await get_tree().process_frame
	return inn


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func test_control_her_talk_ending_in_a_living_room_opens_the_offer() -> void:
	var inn := await _talking_inn()
	assert_true(inn._keeper_npc._is_talking, "CONTROL: she is talking, else nothing below can see the bug")
	inn._keeper_npc._end_dialogue()
	assert_true(inn._rest_pending, "CONTROL: in a living room, her talk ending opens the offer")
	inn.free()


func test_her_talk_ending_while_the_room_is_being_freed_opens_no_offer() -> void:
	var inn := await _talking_inn()
	assert_true(inn._keeper_npc._is_talking, "CONTROL: she is talking when the room starts to go")
	inn._leaving = true
	inn._keeper_npc._end_dialogue()
	assert_false(inn._rest_pending, "her talk ended while the room was being freed and it opened the rest offer on it")
	assert_false(InputLockManager.has_lock("inn_rest_offer"), "and pushed the offer's lock from a room that is going")
	inn.free()


func test_a_real_free_marks_the_room_leaving_before_it_comes_down() -> void:
	var inn := await _talking_inn()
	var seen: Array = []
	inn.tree_exiting.connect(func(): seen.append(inn._leaving))
	inn.free()
	assert_eq(seen, [true], "the room was not yet marked leaving when it left the tree, so her talk ending then still opens the offer")


func test_freeing_the_room_mid_talk_adds_nothing_to_it() -> void:
	var inn := await _talking_inn()
	assert_true(inn._keeper_npc._is_talking, "CONTROL: she is talking when the room goes")
	var before := _orphans()
	InputLockManager.pop_all()
	inn.free()
	await get_tree().process_frame
	assert_eq(_orphans() - before, 0, "freeing the inn mid-talk left the offer's box as orphans: it was added to a room that was leaving")
	assert_false(InputLockManager.has_lock("inn_rest_offer"), "and no offer lock outlives the room")


func test_a_queued_free_mid_talk_adds_nothing_either() -> void:
	var inn := await _talking_inn()
	assert_true(inn._keeper_npc._is_talking, "CONTROL: she is talking when the room is queued out")
	var before := _orphans()
	InputLockManager.pop_all()
	inn.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_orphans() - before, 0, "a queued free mid-talk (how the game leaves a room) left the offer's box as orphans")
	assert_false(InputLockManager.has_lock("inn_rest_offer"), "and no offer lock outlives the room")
