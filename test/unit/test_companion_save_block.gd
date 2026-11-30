extends GutTest

## GameState.companion: it survives a save, an old save without it loads as "absent", and the
## old-save migration marks the arc skipped or a late join owed.

const GameStateScript := preload("res://src/meta/GameState.gd")

var _state = null


func before_each() -> void:
	_state = load("res://test/unit/helpers/companion_state.gd").new()
	_state.snapshot()


func after_each() -> void:
	_state.restore()


func _fresh() -> Node:
	var gs = GameStateScript.new()
	autofree(gs)
	return gs


## What a save file does to the data: every number a float, every array untyped.
func _through_json(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data))


func test_a_new_game_state_has_him_absent() -> void:
	var gs := _fresh()
	assert_eq(str(gs.companion["state"]), "absent")
	for key in ["state", "faction", "faction_override", "script", "rules_snapshot", "snapshot_meta", "scout_heard", "ask_heard"]:
		assert_true(gs.companion.has(key), "the block carries '%s'" % key)


func test_the_block_survives_a_save_and_load() -> void:
	var gs := _fresh()
	gs.join_companion()
	gs.companion["script"] = {"character_id": CompanionData.ID, "name": "Mine", "rules": [
		{"conditions": [{"type": "always"}], "actions": [{"type": "ability", "id": "steal", "target": "lowest_hp_enemy"}], "enabled": true}]}
	gs.companion["rules_snapshot"] = {"rules": []}
	gs.companion["snapshot_meta"] = {"playtime": 12.5, "rule_count": 1, "untouched": false}
	gs.companion["scout_heard"] = {"whispering_cave": true}
	gs.companion["ask_heard"] = {"where_next": true}
	var saved: Dictionary = _through_json(gs._create_save_data())
	assert_true(saved.has("companion"), "the save carries the block")

	var loaded := _fresh()
	loaded._apply_save_data(saved)
	assert_eq(str(loaded.companion["state"]), "with_party")
	assert_eq(str(loaded.companion["faction"]), "enemy")
	assert_eq(str(loaded.companion["faction_override"]), "party")
	assert_eq(str(loaded.companion["script"]["rules"][0]["actions"][0]["id"]), "steal", "his rules are in the save, not the machine")
	assert_eq(int(loaded.companion["snapshot_meta"]["rule_count"]), 1)
	assert_true(bool(loaded.companion["scout_heard"].get("whispering_cave", false)))
	assert_true(bool(loaded.companion["ask_heard"].get("where_next", false)))
	assert_true(loaded.companion_joined(), "the with-party flag came back with the story flags")


func test_an_old_save_without_the_key_loads_as_absent() -> void:
	var gs := _fresh()
	var old: Dictionary = _through_json(gs._create_save_data())
	old.erase("companion")
	assert_false(old.has("companion"), "precondition: this is a save from before he existed")

	var loaded := _fresh()
	loaded.join_companion()
	loaded.story_flags = {}
	loaded._apply_save_data(old)
	assert_eq(loaded.companion, CompanionData.default_state(), "no key means the defaults, not the previous session's companion")
	assert_false(loaded.companion_joined())


func test_a_malformed_block_falls_back_per_field() -> void:
	var clean: Dictionary = CompanionData.sanitize_state({"state": "bogus", "faction": 7, "faction_override": "party", "script": [], "scout_heard": {"a": true, "b": false}})
	assert_eq(str(clean["state"]), "absent")
	assert_eq(str(clean["faction"]), "enemy")
	assert_eq(str(clean["faction_override"]), "party")
	assert_eq(clean["script"], {})
	assert_eq(clean["scout_heard"], {"a": true})
	assert_eq(CompanionData.sanitize_state(null), CompanionData.default_state())


func test_new_game_forgets_him() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/meta/GameState.gd")
	var at: int = src.find("func reset_game_state")
	assert_gt(at, -1)
	assert_true(src.substr(at, src.find("\nfunc ", at + 1) - at).contains("companion = CompanionData.default_state()"),
		"reset_game_state wipes the whole party state the suite shares, so it is pinned by source: New Game must reset the block")


func test_migration_past_the_w4_naming_skips_the_arc() -> void:
	var gs := _fresh()
	gs.worlds_unlocked = 4
	gs.game_constants["cutscene_flag_world4_chapter4_complete"] = true
	gs.migrate_companion_for_old_saves()
	assert_true(gs.is_story_flag_set(CompanionData.FLAG_ARC_SKIPPED), "past the naming with no join: he never appears")
	assert_false(gs.is_story_flag_set(CompanionData.FLAG_LATE_JOIN_PENDING))
	assert_false(gs.companion_joined())


func test_migration_in_w2_to_w4_owes_a_late_join() -> void:
	for world in [2, 3, 4]:
		var gs := _fresh()
		gs.current_world = world
		gs.worlds_unlocked = world
		gs.migrate_companion_for_old_saves()
		assert_true(gs.is_story_flag_set(CompanionData.FLAG_LATE_JOIN_PENDING), "world %d with no join: a late join is owed" % world)
		assert_false(gs.is_story_flag_set(CompanionData.FLAG_ARC_SKIPPED))
		assert_eq(str(gs.companion["state"]), "absent", "the flag is all it sets; he has not joined yet")


func test_migration_leaves_a_w1_save_and_a_joined_save_alone() -> void:
	var w1 := _fresh()
	w1.migrate_companion_for_old_saves()
	assert_false(w1.is_story_flag_set(CompanionData.FLAG_LATE_JOIN_PENDING), "a W1 save meets him the normal way")
	assert_false(w1.is_story_flag_set(CompanionData.FLAG_ARC_SKIPPED))

	var joined := _fresh()
	joined.join_companion()
	joined.worlds_unlocked = 5
	joined.game_constants["cutscene_flag_world4_chapter4_complete"] = true
	joined.migrate_companion_for_old_saves()
	assert_false(joined.is_story_flag_set(CompanionData.FLAG_ARC_SKIPPED), "a save that has him keeps him")
	assert_true(joined.companion_joined())


func test_every_load_runs_the_migration() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var at: int = src.find("func _restore_party_from_save_data")
	assert_gt(at, -1)
	assert_true(src.substr(at, src.find("\nfunc ", at + 1) - at).contains("GameState.migrate_companion_for_old_saves()"),
		"every load path restores through here, so this is where the migration must be called")
