extends GutTest

## struktured 2026-11-30 (cowir-main 29782): an Ember Warden elite, boss level - 2, guards the stair past the Big Key door on the floor before Pyrroth's arena.
## Victory rides pending_boss_defeat, because the cave scene is freed during the battle transition.

const CAVE := "res://src/maps/dungeons/FireDragonCave.gd"
const WARDEN := "ember_warden"
const FLAG := "ember_warden_defeated"

var _had_flag := false
var _old_flag = null
var _old_dungeon_flags = null
var _had_dungeon_flags := false


func before_each() -> void:
	_had_flag = GameState.story_flags.has(FLAG)
	_old_flag = GameState.story_flags.get(FLAG, null)
	_had_dungeon_flags = GameState.game_constants.has("dungeon_flags")
	_old_dungeon_flags = (GameState.game_constants.get("dungeon_flags", {}) as Dictionary).duplicate(true)


func after_each() -> void:
	if _had_flag:
		GameState.story_flags[FLAG] = _old_flag
	else:
		GameState.story_flags.erase(FLAG)
	if _had_dungeon_flags:
		GameState.game_constants["dungeon_flags"] = _old_dungeon_flags
	else:
		GameState.game_constants.erase("dungeon_flags")


func _mons() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))


func test_floor_the_cave_has_the_guard() -> void:
	var cave = load(CAVE).new()
	for m in ["_warden_defeated", "_trigger_warden_battle", "_on_stairs_up_entered"]:
		assert_true(cave.has_method(m), "FireDragonCave.%s exists" % m)
	assert_eq(str(cave.WARDEN_ID), WARDEN)
	assert_eq(str(cave.WARDEN_FLAG), FLAG)
	cave.free()


func test_the_warden_is_an_elite_two_levels_under_pyrroth_and_resolves() -> void:
	var mons := _mons()
	var w: Dictionary = mons.get(WARDEN, {})
	assert_false(w.is_empty(), "ember_warden exists in monsters.json")
	var pyrroth: int = int((mons["fire_dragon"] as Dictionary)["level"])
	assert_eq(int(w.get("level", 0)), pyrroth - 2, "boss level - 2 (Pyrroth is %d)" % pyrroth)
	assert_true(bool(w.get("miniboss", false)), "an elite, not trash")
	for aid in w.get("abilities", []):
		assert_true(JobSystem.get_ability(str(aid)).size() > 0, "ability resolves: %s" % aid)
	for drop in w.get("drop_table", []):
		assert_true(ItemSystem.get_item(str((drop as Dictionary).get("item", ""))).size() > 0, "drop resolves: %s" % str(drop))
	var ps: Dictionary = (mons["fire_dragon"] as Dictionary)["stats"]
	var ws: Dictionary = w["stats"]
	assert_lt(int(ws["max_hp"]), int(ps["max_hp"]), "a shorter fight than the dragon")
	assert_gt(int(ws["max_hp"]), int((mons["cave_rat_king"] as Dictionary)["stats"]["max_hp"]), "and a longer one than the Rat King: the cave has climbed")
	assert_true("ice" in w.get("weaknesses", []), "it teaches the dragon's own weakness")


func test_it_has_a_sprite_and_a_bestiary_page() -> void:
	var sm: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))
	var entry: Dictionary = (sm["monster_sheets"] as Dictionary).get(WARDEN, {})
	assert_false(entry.is_empty(), "a monster_sheets entry (absent = procedural slime)")
	assert_true(ResourceLoader.exists(str(entry.get("path", ""))), "its sheet exists: %s" % str(entry.get("path", "")))
	assert_eq(str(entry.get("tier", "")), "T1", "a placeholder alias is labelled T1")
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/bestiary.json"))
	assert_true(b.has(WARDEN), "a bestiary page")


func test_the_stair_is_barred_until_the_warden_falls_and_a_dragon_slayer_is_grandfathered() -> void:
	var cave = load(CAVE).new()
	GameState.story_flags.erase(FLAG)
	GameState.game_constants["dungeon_flags"] = {}
	assert_false(cave._warden_defeated(), "no flag: the last stair is barred")
	GameState.story_flags[FLAG] = true
	assert_true(cave._warden_defeated(), "the Warden's flag opens it")
	GameState.story_flags.erase(FLAG)
	GameState.game_constants["dungeon_flags"] = {FLAG: true}
	assert_true(cave._warden_defeated(), "the dungeon flag alone opens it too")
	GameState.game_constants["dungeon_flags"] = {str(cave.boss_flag_key): true}
	assert_true(cave._warden_defeated(), "GRANDFATHER: a save past Pyrroth is never walled off")
	cave.free()


func test_only_the_final_ascent_is_guarded_and_victory_rides_the_pending_spec() -> void:
	var src := FileAccess.get_file_as_string(CAVE)
	var i: int = src.find("func _on_stairs_up_entered")
	assert_gt(i, -1, "the cave overrides the stair")
	var body: String = src.substr(i, 420)
	assert_true(body.contains("total_floors - 1"), "only the stair to the arena is audited")
	assert_true(body.contains("_warden_defeated()"))
	assert_true(body.contains("super._on_stairs_up_entered"), "and it falls through once the Warden is down")
	var j: int = src.find("func _trigger_warden_battle")
	var fight: String = src.substr(j, 420)
	assert_true(fight.contains("pending_boss_defeat") and fight.contains('"story_flags": [WARDEN_FLAG]'), "the flag rides the central spec")
	assert_true(fight.contains("battle_triggered.emit([WARDEN_ID])"), "and the fight is the Warden")


func test_the_only_way_onto_the_guarded_stair_is_through_the_great_door() -> void:
	var cave = load(CAVE).new()
	var guard_floor: int = int(cave.total_floors) - 1
	var rows: Array = cave.floor_layouts[guard_floor]
	var stair := Vector2i(-1, -1)
	for y in rows.size():
		var x: int = str(rows[y]).find("U")
		if x >= 0:
			stair = Vector2i(x, y)
	assert_gt(stair.x, -1, "the guard floor has an up stair")
	var ways: Array = []
	for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var c: Vector2i = stair + d
		if c.y >= 0 and c.y < rows.size() and c.x >= 0 and c.x < str(rows[c.y]).length():
			var ch: String = str(rows[c.y])[c.x]
			if ch != "M":
				ways.append(ch)
	assert_gt(ways.size(), 0, "FLOOR: the stair can be reached at all")
	assert_eq(ways.count("V"), ways.size(), "every way onto the stair is a great door (key first, then the Warden): %s" % [ways])
	assert_true((cave.floor_encounter_pools[cave.total_floors] as Array).is_empty(), "the arena floor itself has no trash")
	cave.free()


func test_the_floors_climb_toward_the_warden_and_never_past_the_dragon() -> void:
	var cave = load(CAVE).new()
	var mons := _mons()
	var pyrroth: int = int((mons["fire_dragon"] as Dictionary)["level"])
	var last := 0
	var seen := 0
	for f in range(1, int(cave.total_floors)):
		for id in cave.floor_encounter_pools.get(f, []):
			var lv: int = EncounterSystem.spawn_level_of(str(id))
			assert_gt(lv, 0, "floor %d's %s names its level" % [f, id])
			assert_gte(lv, last, "floor %d never drops below the floor above it" % f)
			assert_lt(lv, pyrroth, "trash stays under Pyrroth")
			seen += 1
		for id in cave.floor_encounter_pools.get(f, []):
			last = maxi(last, EncounterSystem.spawn_level_of(str(id)))
	assert_gt(seen, 8, "FLOOR: the ramp was actually walked")
	assert_gte(last, int((mons[WARDEN] as Dictionary)["level"]), "the floor he guards is at least his level, so he is a step up in kind and not a wall")
	cave.free()
