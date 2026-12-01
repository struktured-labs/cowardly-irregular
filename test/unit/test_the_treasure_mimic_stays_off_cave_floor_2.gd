extends GutTest

## Demo 2026-11-30: the Treasure Mimic (L9, 724 HP, 95 ATK) rolled from the floor-agnostic miniboss_cave
## pool on Whispering Cave floor 2 and one-shot a Lv2 party member. It may appear from floor 3 on.
## Stats are not changed. The fight is still labelled "BOSS BATTLE" even though you can flee — noted, not fixed here.

var _saved_id: String = ""
var _saved_floor: int = 0
var _saved_chance: float = 0.0


func before_each() -> void:
	_saved_id = EncounterSystem.current_dungeon_id
	_saved_floor = EncounterSystem.current_dungeon_floor
	_saved_chance = EncounterSystem.miniboss_chance
	EncounterSystem.clear_dungeon_depth()


func after_each() -> void:
	EncounterSystem.miniboss_chance = _saved_chance
	if _saved_id == "":
		EncounterSystem.clear_dungeon_depth()
	else:
		EncounterSystem.set_dungeon_depth(_saved_id, _saved_floor)


func test_floor_2_never_draws_the_treasure_mimic() -> void:
	EncounterSystem.set_dungeon_depth("whispering_cave", 2)
	for _i in 40:
		var party: Array = EncounterSystem._try_generate_miniboss()
		for enemy in party:
			assert_ne(str(enemy.get("id", "")), "treasure_mimic",
				"Treasure Mimic must not roll on Whispering Cave floor 2")


func test_floor_1_never_draws_the_treasure_mimic() -> void:
	EncounterSystem.set_dungeon_depth("whispering_cave", 1)
	for _i in 40:
		var party: Array = EncounterSystem._try_generate_miniboss()
		for enemy in party:
			assert_ne(str(enemy.get("id", "")), "treasure_mimic",
				"Treasure Mimic must not roll on Whispering Cave floor 1 either")


func test_floor_3_can_still_draw_the_treasure_mimic() -> void:
	EncounterSystem.set_dungeon_depth("whispering_cave", 3)
	var ids: Array = []
	for _i in 80:
		var party: Array = EncounterSystem._try_generate_miniboss()
		for enemy in party:
			ids.append(str(enemy.get("id", "")))
	assert_true("treasure_mimic" in ids, "from floor 3 the cave miniboss pool must still be able to roll Treasure Mimic (got %s)" % [ids])


func test_the_filter_leaves_other_cave_minibosses_on_floor_2() -> void:
	EncounterSystem.set_dungeon_depth("whispering_cave", 2)
	var filtered: Array = EncounterSystem._filter_depth_gated_minibosses(["cave_troll", "treasure_mimic", "cursed_armor", "crystal_golem"])
	assert_eq(filtered, ["cave_troll", "cursed_armor", "crystal_golem"],
		"only Treasure Mimic is gated; the rest of miniboss_cave still rolls on floor 2")


func test_unset_depth_does_not_change_the_pool() -> void:
	EncounterSystem.clear_dungeon_depth()
	var pool := ["cave_troll", "treasure_mimic", "cursed_armor", "crystal_golem"]
	assert_eq(EncounterSystem._filter_depth_gated_minibosses(pool), pool,
		"outside a gated dungeon the miniboss pool is unchanged")


func test_treasure_mimic_stats_are_unchanged() -> void:
	# This lane must not retune the mimic. Pin the authored row and the spawned enemy against it.
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	assert_true(parsed is Dictionary, "CONTROL: monsters.json parses")
	var row: Dictionary = parsed.get("treasure_mimic", {})
	var stats: Dictionary = row.get("stats", {})
	assert_eq(int(stats.get("max_hp", 0)), 724, "Treasure Mimic HP must stay 724")
	assert_eq(int(stats.get("attack", 0)), 95, "Treasure Mimic ATK must stay 95")
	assert_eq(int(row.get("level", 0)), 9, "Treasure Mimic level must stay 9")
	var spawned: Dictionary = EncounterSystem._create_enemy_data("treasure_mimic")
	assert_eq(int(spawned.get("max_hp", spawned.get("hp", 0))), 724, "a spawned Treasure Mimic must still have 724 HP")
	assert_eq(int(spawned.get("attack", spawned.get("atk", 0))), 95, "a spawned Treasure Mimic must still have 95 ATK")


func test_whispering_cave_tells_the_encounter_system_its_floor() -> void:
	var src := FileAccess.get_file_as_string("res://src/maps/dungeons/WhisperingCave.gd")
	assert_gt(src.length(), 1000, "CONTROL: read a real file")
	assert_true(src.contains("set_dungeon_depth(\"whispering_cave\", floor)"),
		"WhisperingCave must publish its floor to EncounterSystem when encounters are updated")
	assert_true(src.contains("clear_dungeon_depth()"),
		"and clear that latch when the cave leaves the tree")
