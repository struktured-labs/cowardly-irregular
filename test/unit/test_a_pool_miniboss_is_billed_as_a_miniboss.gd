extends GutTest

## Overnight playtest 2026-11-30 (Grok Bot, run r5 on .858): a Treasure Mimic rolled from the
## `miniboss_cave` pool on Whispering Cave floor 2 and the battle log opened with the full crown,
## "👑  BOSS BATTLE!  👑". It is a miniboss (catalog `miniboss`, not `boss`; escape stays allowed).
## spawn_miniboss already bills its fights "⚔️  MINIBOSS BATTLE!  ⚔️", and
## test_a_miniboss_is_a_miniboss_whichever_door_it_came_through pins "a miniboss must keep its own
## wording, not inherit the boss title" for that one door. The encounter, forced and autogrind doors
## all fell back to the crown. The crown now needs a true boss; minibosses alone get the miniboss title.

const MONSTERS := "res://data/monsters.json"
const CROWN := "👑  BOSS BATTLE!  👑"
const MINI := "MINIBOSS BATTLE!"


class SpawnHost:
	extends Node
	var encounter_enemies: Array = []
	var forced_enemies: Array = []
	var autogrind_enemy_data: Array = []
	var force_miniboss: bool = false
	var enemy_positions: Array = [0, 0, 0]
	var test_enemies: Array = []
	var _boss_dialogue_data = null
	var log_lines: Array[String] = []

	func log_message(message: String) -> void:
		log_lines.append(message)

	func _update_ui() -> void:
		pass

	func _on_enemy_hp_changed(_o, _n, _i) -> void:
		pass

	func _on_enemy_died(_i) -> void:
		pass

	func _on_status_added(_s, _c) -> void:
		pass

	func _on_status_removed(_s, _c) -> void:
		pass

	func _on_status_tick_damage(_a, _s, _t) -> void:
		pass

	func _on_status_tick_heal(_a, _s, _t) -> void:
		pass


func _log_of(door: String, ids: Array) -> String:
	var host := SpawnHost.new()
	add_child_autofree(host)
	var spawner := BattleEnemySpawner.new(host)
	match door:
		"encounter":
			host.encounter_enemies = ids
			spawner.spawn_encounter_enemies()
		"forced":
			host.forced_enemies = ids
			spawner.spawn_forced_enemies()
		"data":
			spawner.spawn_from_data(ids)
	assert_gt(host.test_enemies.size(), 0, "FLOOR: the %s door spawned nothing for %s" % [door, str(ids)])
	return "\n".join(host.log_lines)


func _catalog() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MONSTERS))
	assert_true(parsed is Dictionary, "FLOOR: monsters.json must parse")
	if not (parsed is Dictionary):
		return {}
	return (parsed as Dictionary).get("monsters", parsed)


func test_the_mimic_from_an_encounter_is_billed_as_a_miniboss() -> void:
	var log := _log_of("encounter", ["treasure_mimic"])
	assert_string_contains(log, MINI, "the pool miniboss the playtest met must be billed as one. Log: %s" % log)
	assert_false(log.contains(CROWN), "and must not wear the boss crown. Log: %s" % log)
	assert_string_contains(log, "Treasure Mimic appeared!", "and must still name what showed up")


func test_a_true_boss_from_an_encounter_keeps_the_crown() -> void:
	## CONTROL: without it the arm above passes for a version that bills every boss as a miniboss.
	var log := _log_of("encounter", ["cave_rat_king"])
	assert_string_contains(log, CROWN, "the Cave Rat King must keep the crown. Log: %s" % log)
	assert_false(log.contains(MINI), "and must not be billed as a miniboss. Log: %s" % log)


func test_a_boss_beside_a_miniboss_keeps_the_crown() -> void:
	var log := _log_of("encounter", ["cave_rat_king", "treasure_mimic"])
	assert_string_contains(log, CROWN, "a fight with a true boss in it is a boss fight. Log: %s" % log)


func test_the_forced_door_bills_a_miniboss_as_one() -> void:
	var log := _log_of("forced", ["cave_troll"])
	assert_string_contains(log, MINI, "a forced miniboss fight must be billed as one. Log: %s" % log)
	assert_false(log.contains(CROWN), "and must not wear the crown. Log: %s" % log)
	var boss_log := _log_of("forced", ["chancellor_mordaine"])
	assert_string_contains(boss_log, CROWN, "CONTROL: a forced Mordaine keeps the crown. Log: %s" % boss_log)


func test_the_grind_door_bills_a_miniboss_as_one() -> void:
	var log := _log_of("data", [{"id": "cave_troll", "name": "Cave Troll", "max_hp": 300, "miniboss": true}])
	assert_string_contains(log, MINI, "a grind miniboss must be billed as one. Log: %s" % log)
	assert_false(log.contains(CROWN), "and must not wear the crown. Log: %s" % log)
	var meta_log := _log_of("data", [AutogrindSystem.build_meta_boss_enemy_data(false)])
	assert_string_contains(meta_log, CROWN, "CONTROL: the grind's meta-boss keeps the crown. Log: %s" % meta_log)


## Derived: every catalog id flagged miniboss and not boss, through the door the pools use.
func test_every_catalog_miniboss_is_billed_as_one() -> void:
	var cat := _catalog()
	var minis: Array[String] = []
	for id in cat.keys():
		var m: Variant = cat[id]
		if m is Dictionary and bool((m as Dictionary).get("miniboss", false)) and not bool((m as Dictionary).get("boss", false)):
			minis.append(str(id))
	assert_gt(minis.size(), 3, "FLOOR: the catalog should hold the W1 pool minibosses (found %d)" % minis.size())
	var crowned: Array[String] = []
	for id in minis:
		if _log_of("encounter", [id]).contains(CROWN):
			crowned.append(id)
	assert_eq(crowned, [] as Array[String], "these minibosses still wear the boss crown: %s" % str(crowned))
