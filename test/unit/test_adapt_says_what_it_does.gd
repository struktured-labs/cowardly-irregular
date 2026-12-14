extends GutTest

## Adapt said "Learns from the last ability used against it and gains resistance", while its arm (adapt_resistance) gives a flat DEF buff whatever struck it, which magic ignores. The text now says what the arm does; whether it should learn is held for struktured (cowir-main 33764).

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")

var _guard = null


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()


func after_each() -> void:
	if _guard != null:
		_guard.restore()


func _slime() -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": "Slime", "max_hp": 900, "max_mp": 50, "attack": 20, "defense": 20, "magic": 20, "magic_defense": 20, "speed": 10})
	add_child_autofree(c)
	c.learned_abilities.append("adapt")
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	BattleManager.enemy_party.append(c)
	return c


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_eq(str(JobSystem.get_ability("adapt").get("effect", "")), "adapt_resistance", "CONTROL: Adapt still routes to the flat-DEF arm this text describes")
	assert_true(BattleManager.has_method("_execute_ability"), "live's ability executor")


func test_the_arm_raises_physical_defense_and_not_magic_defense() -> void:
	var c := _slime()
	var def0 = c.get_buffed_stat("defense", c.defense)
	var mdef0 = c.get_buffed_stat("magic_defense", c.magic_defense)
	BattleManager._execute_ability(c, "adapt", [c])
	assert_gt(c.get_buffed_stat("defense", c.defense), def0, "Adapt raises DEF (%d -> %d)" % [def0, c.get_buffed_stat("defense", c.defense)])
	assert_eq(c.get_buffed_stat("magic_defense", c.magic_defense), mdef0, "and leaves magic defense alone")


func test_the_description_says_what_the_arm_does() -> void:
	var text := str(JobSystem.get_ability("adapt").get("description", "")).to_lower()
	assert_true(text.contains("defense"), "the text names the stat it raises: %s" % text)
	assert_true(text.contains("physical"), "and that it is physical, since magic reads magic defense: %s" % text)
	for promise in ["learn", "last ability", "resistan"]:
		assert_false(text.contains(promise), "the text must not promise '%s', which the arm does not do: %s" % [promise, text])
