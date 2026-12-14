extends GutTest

## The grind's support twins hand-copied live's defaults and dispel list, so a change in live drifted silently (adhoc 33907, main 33908). Both engines now read one BattleManager const each.

const SHARED := ["ADAPT_DEF_MOD", "ABILITY_WEAKEN_MOD", "BRAVE_AP_GRANT", "REASSIGN_STATS", "REASSIGN_UP_MOD", "REASSIGN_DOWN_MOD", "DISPEL_ONE_POSITIVE"]


func _code(path: String) -> String:
	var out: PackedStringArray = []
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var t := line.strip_edges()
		if t.begins_with("#") or t.begins_with("const "):
			continue
		out.append(line)
	return "\n".join(out)


func test_the_subject_exposes_what_these_arms_drive() -> void:
	var consts: Dictionary = load("res://src/battle/BattleManager.gd").get_script_constant_map()
	for name in SHARED:
		assert_true(consts.has(name), "BattleManager declares %s" % name)
	assert_eq(consts.get("DISPEL_ONE_POSITIVE", []).size(), 8, "CONTROL: the dispel list was read whole")


func test_live_reads_each_shared_value_in_code() -> void:
	var live := _code("res://src/battle/BattleManager.gd")
	for name in SHARED:
		assert_true(live.contains(name), "live's arm reads %s instead of its own literal" % name)


func test_the_grind_reads_each_shared_value_from_live() -> void:
	var grind := _code("res://src/autogrind/HeadlessBattleResolver.gd")
	for name in SHARED:
		assert_true(grind.contains("BattleManager." + name), "the grind reads BattleManager.%s instead of a copy" % name)


func test_a_grind_reassign_uses_live_values() -> void:
	var res = load("res://src/autogrind/HeadlessBattleResolver.gd").new()
	var c := Combatant.new()
	c.initialize({"name": "Var", "max_hp": 900, "max_mp": 200, "attack": 40, "defense": 40, "magic": 40, "speed": 40})
	add_child_autofree(c)
	c.current_mp = 200
	c.learned_abilities.append("reassign")
	res._player_party = []
	res._enemy_party = [c]
	res._resolve_ability(c, "reassign", [c])
	var mods: Array = []
	for b in c.active_buffs + c.active_debuffs:
		mods.append(float((b as Dictionary).get("modifier", 0.0)))
	assert_eq(mods.size(), 1, "CONTROL: reassign left one buff or debuff: %s" % [mods])
	assert_true(mods.has(BattleManager.REASSIGN_UP_MOD) or mods.has(BattleManager.REASSIGN_DOWN_MOD), "its size is live's: %s" % [mods])
