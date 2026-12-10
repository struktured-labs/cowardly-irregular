extends GutTest

## struktured 2026-07-18: "masterites nowhere to be found." All four W1
## Masterites gated on get_story_flag("cave_rat_king_defeated") — but that
## flag lives in game_constants.dungeon_flags (4th namespace), so the prereq
## never read true and every Masterite stayed invisible. QuestLog patched
## this locally on 2026-07-15; now the CANONICAL helper covers the namespace
## so no consumer can miss it again.

var _saved_constants: Dictionary = {}
var _saved_story = null


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)


func after_each() -> void:
	GameState.game_constants = _saved_constants.duplicate(true)
	GameState.story_flags = _saved_story.duplicate(true)


func test_canonical_helper_reads_dungeon_flags() -> void:
	GameState.story_flags.clear()
	GameState.game_constants["dungeon_flags"] = {"cave_rat_king_defeated": true}
	assert_true(GameState.is_story_flag_set("cave_rat_king_defeated"),
		"dungeon boss flags are the 4th namespace — the canonical helper must see them")
	assert_false(GameState.is_story_flag_set("fire_dragon_defeated"),
		"unset dungeon flags stay false")


func test_masterite_prereq_fires_from_dungeon_flag() -> void:
	GameState.story_flags.clear()
	GameState.game_constants["dungeon_flags"] = {"cave_rat_king_defeated": true}
	var m = load("res://src/exploration/MasteriteEncounter.gd").new()
	m.archetype = "warden"
	m.monster_id = "masterite_warden_medieval"
	m.prereq_flag = "cave_rat_king_defeated"
	add_child_autofree(m)
	await get_tree().process_frame
	assert_true(m.visible,
		"post-Rat-King, the Warden must RENDER — the bare get_story_flag read left all four W1 Masterites invisible")
	assert_true(m.monitoring, "and its encounter zone must be armed")


func test_masterite_hidden_before_prereq() -> void:
	GameState.story_flags.clear()
	GameState.game_constants["dungeon_flags"] = {}
	var m = load("res://src/exploration/MasteriteEncounter.gd").new()
	m.archetype = "warden"
	m.monster_id = "masterite_warden_medieval"
	m.prereq_flag = "cave_rat_king_defeated"
	add_child_autofree(m)
	await get_tree().process_frame
	assert_false(m.visible, "pre-Rat-King the Warden stays hidden — the gate itself is intended design")


func test_encounter_uses_canonical_helper() -> void:
	var src := FileAccess.get_file_as_string("res://src/exploration/MasteriteEncounter.gd")
	assert_false("GameState.get_story_flag(" in src,
		"MasteriteEncounter must route flag reads through is_story_flag_set — bare get_story_flag misses 3 of the 4 namespaces")


## #406: a new game walked north into Eldertree, met an L9 Tempo with no escape, and Retry looped it 31 times.
func _tempo() -> Node:
	var m = load("res://src/exploration/MasteriteEncounter.gd").new()
	m.archetype = "tempo"
	m.monster_id = "masterite_tempo_medieval"
	m.quest_flag = "quest_w1_eldertree_rangers_house_searched"
	m.prereq_flag = "quest_w1_eldertree_rangers_house_searched"
	return m


func test_a_new_game_does_not_meet_tempo() -> void:
	GameState.story_flags.clear()
	var m = _tempo()
	add_child_autofree(m)
	await get_tree().process_frame
	assert_false(m.visible, "before the rangers' house is searched Tempo is not in the forest")
	assert_false(m.monitoring, "and walking over its spot fires nothing")


func test_searching_the_house_brings_tempo_out_without_leaving() -> void:
	GameState.story_flags.clear()
	var m = _tempo()
	add_child_autofree(m)
	await get_tree().process_frame
	assert_false(m.visible, "CONTROL: hidden before the search")
	assert_true(QuestSystem.objective_advanced.is_connected(m._on_quest_progress), "the gated trigger listens for the step that opens it")
	GameState.set_story_flag("quest_w1_eldertree_rangers_house_searched")
	m._on_quest_progress()
	await get_tree().physics_frame
	assert_true(m.visible, "the search reveals Tempo in the same visit")
	assert_true(m.monitoring, "and arms its zone")
	assert_true(m.body_entered.is_connected(m._on_body_entered), "and connects the fire once, not per progress event")
	m._on_quest_progress()
	assert_eq(m.body_entered.get_connections().size(), 1, "a second quest event does not re-arm it")
