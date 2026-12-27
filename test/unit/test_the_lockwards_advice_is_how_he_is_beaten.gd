extends GutTest
## 2026-12-27 (cowir-story): the Bestiary and the hint told the Rogue to wait for a flank that never opens. The key is the opening: Steal it first, then Backstab.

const KEY_FOE := "rogue_lockward"


func _table(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _tip(job: String, tier: int) -> String:
	return str((TutorialHints.HINTS["spotlight_hint_%s_%d" % [job, tier]] as Dictionary)["body"])


func test_no_advice_tells_the_rogue_to_wait_for_a_flank() -> void:
	var foe: Dictionary = _table("res://data/monsters.json")[KEY_FOE]
	var lines: Array = [str((foe["one_shot"] as Dictionary)["setup_hint"]), str((_table("res://data/bestiary.json")[KEY_FOE] as Dictionary)["flavor"])]
	for tier in [1, 2, 3]:
		lines.append(_tip("rogue", tier))
	for line in lines:
		assert_ne(line, "", "CONTROL: there is advice to read")
		assert_false("flank" in line, "no flank ever opens: %s" % line)
		assert_false("sigil turns" in line, "he has no such turns: %s" % line)


func test_the_first_steal_never_misses_and_cracks_the_plate() -> void:
	var foe: Dictionary = _table("res://data/monsters.json")[KEY_FOE]
	assert_true(bool(foe["first_steal_guaranteed"]), "tip III says the first try never misses")
	assert_eq(str((foe["steal_response"] as Dictionary)["type"]), "vulnerability", "the crack is a lasting weakness")
	assert_gt(float((foe["steal_response"] as Dictionary)["modifier"]), 0.0)
	assert_has(BattleManager.WARDEN_CRACK_DEEPENERS, "backstab", "every Backstab widens it")
	assert_gt(BattleManager.WARDEN_CRACK_STACK_DELTA, 0.0)
	assert_has(foe["counter_abilities"], "masterite_counter_stance", "he answers a blow with the stance the tip names")
	var stance: Dictionary = _table("res://data/abilities.json")["masterite_counter_stance"]
	assert_eq(str(stance["stat"]), "attack", "and it makes him hit harder")
	assert_string_contains(_tip("rogue", 3), "Steal on turn one")


## Played on the real rules: the crack opens on the Steal and widens on the Backstab.
func test_the_crack_opens_on_the_key_and_widens_on_a_backstab() -> void:
	var foe := Combatant.new()
	foe.combatant_name = "The Lockward"
	foe.max_hp = 9999
	foe.current_hp = 9999
	foe.set_meta("monster_type", KEY_FOE)
	add_child_autofree(foe)
	assert_true(BattleManager._first_steal_guaranteed(foe), "the first try is certain")
	BattleManager._apply_steal_response(foe)
	assert_false(BattleManager._first_steal_guaranteed(foe), "only the first")
	var opened: float = _crack(foe)
	assert_gt(opened, 0.0, "the key is gone and the plate has cracked")
	BattleManager._maybe_deepen_warden_crack(null, foe, "backstab")
	assert_gt(_crack(foe), opened, "a Backstab widens it")


func _crack(foe: Combatant) -> float:
	for d in foe.active_debuffs:
		if str(d.get("effect", "")) == "Vault Crack":
			return float(d.get("modifier", 0.0))
	return 0.0


func test_the_right_element_hits_half_again_as_hard() -> void:
	var foe := Combatant.new()
	add_child_autofree(foe)
	foe.elemental_weaknesses.assign(["fire"])
	assert_almost_eq(foe.calculate_elemental_modifier("fire") / foe.calculate_elemental_modifier("ice"), 1.5, 0.001, "Mage tip II says half again")
	assert_string_contains(_tip("mage", 2), "half again as hard")
	assert_does_not_have(_table("res://data/monsters.json")["mage_prismatic_construct"]["resistances"], "ice", "and the wrong one is not resisted")
