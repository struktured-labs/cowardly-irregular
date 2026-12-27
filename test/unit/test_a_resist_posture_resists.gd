extends GutTest

## cowir-main, .941 playtest follow-up: Mordaine and the four dragons can all pick "I resist fire / ice / lightning", and nothing happened, because no boss owns a resist ability. The posture now raises a ward for two rounds.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
var _guard
var _log: Array = []


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_log = []
	BattleManager.battle_log_message.connect(_hear)


func after_each() -> void:
	BattleManager.battle_log_message.disconnect(_hear)
	_guard.restore()


func _hear(line: String) -> void:
	_log.append(line)


func _boss(row: Dictionary) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": str(row["name"]), "max_hp": 5000, "max_mp": 200, "attack": 40, "defense": 30, "magic": 40, "speed": 12})
	for w in row.get("weaknesses", []):
		c.elemental_weaknesses.append(str(w))
	for r in row.get("resistances", []):
		c.elemental_resistances.append(str(r))
	add_child_autofree(c)
	return c


## Every [monster row, resist intent] pair the data can produce, found by the boss's own persona.
func _pairs() -> Array:
	var dialogue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json"))
	var out: Array = []
	for id in EncounterSystem.monster_database:
		var row: Dictionary = EncounterSystem.monster_database[id]
		var probe := Combatant.new()
		probe.combatant_name = str(row.get("name", ""))
		probe.set_meta("monster_type", id)
		var persona: String = BattleManager._boss_persona_id(probe)
		probe.free()
		var entry: Variant = dialogue.get(persona, {})
		for it in (entry as Dictionary).get("scripted_intents", []) if entry is Dictionary else []:
			if str(it.get("id", "")).ends_with("_resist"):
				out.append([row, str(it["id"])])
	return out


func test_every_resist_posture_a_boss_can_take_makes_that_element_hurt_less() -> void:
	var pairs := _pairs()
	assert_gt(pairs.size(), 14, "CONTROL: five bosses author three each (%d found)" % pairs.size())
	var raised := 0
	for p in pairs:
		var boss := _boss(p[0])
		var element: String = str(p[1]).trim_suffix("_resist")
		var before: float = boss.calculate_elemental_modifier(element)
		BattleManager._raise_posture_ward(boss, p[1], false)
		var after: float = boss.calculate_elemental_modifier(element)
		if before <= 0.5:
			assert_eq(after, before, "%s already resists %s; the words are true as they stand" % [p[0]["name"], element])
		else:
			raised += 1
			assert_almost_eq(after, before - 0.5, 0.001, "%s / %s: one step down from %.1f" % [p[0]["name"], p[1], before])
	assert_gt(raised, 4, "CONTROL: several of them really change something (%d)" % raised)


func test_the_posture_raises_it_when_the_boss_takes_it() -> void:
	var boss := _boss(EncounterSystem.monster_database["ice_dragon"])
	boss.set_meta("monster_type", "ice_dragon")
	assert_eq(boss.calculate_elemental_modifier("fire"), 1.5, "CONTROL: Glacius is weak to fire")
	var seen := false
	for i in 200:
		boss.set_meta("boss_dialogue_phase", 0)
		boss.remove_status("fire_ward")
		BattleManager._update_boss_dialogue_phase(boss)
		var takes_it: bool = str(boss.get_meta("llm_intent", "")) == "fire_resist"
		seen = seen or takes_it
		assert_eq(boss.has_status("fire_ward"), takes_it, "a fire ward stands exactly when he takes that posture")
	assert_true(seen, "CONTROL: he took it at least once in 200")
	assert_true(_log.any(func(l): return "wards against fire" in l), "and the log says so")


func test_it_stands_two_rounds_and_then_the_weakness_is_back() -> void:
	var boss := _boss(EncounterSystem.monster_database["ice_dragon"])
	BattleManager._raise_posture_ward(boss, "fire_resist", false)
	assert_false(boss.is_weak_to("fire"), "a rule that looks for a weakness finds none")
	boss.end_turn()
	assert_eq(boss.calculate_elemental_modifier("fire"), 1.0, "still up in the second round")
	boss.end_turn()
	assert_eq(boss.calculate_elemental_modifier("fire"), 1.5, "gone after it")
	assert_true(boss.is_weak_to("fire"))


func test_it_touches_no_other_element_and_can_be_dispelled() -> void:
	var boss := _boss(EncounterSystem.monster_database["ice_dragon"])
	BattleManager._raise_posture_ward(boss, "fire_resist", false)
	assert_eq(boss.calculate_elemental_modifier("lightning"), 1.5, "lightning still finds him weak")
	boss.dispel()
	assert_eq(boss.calculate_elemental_modifier("fire"), 1.5, "a dispel takes the ward down")


func test_the_grind_gets_the_ward_without_the_words() -> void:
	var boss := _boss(EncounterSystem.monster_database["ice_dragon"])
	BattleManager._raise_posture_ward(boss, "fire_resist", true)
	assert_true(boss.has_status("fire_ward"))
	assert_eq(_log, [], "quiet means no log line")


func test_other_postures_raise_nothing() -> void:
	var boss := _boss(EncounterSystem.monster_database["ice_dragon"])
	for id in ["aggress", "turtle", "focus_healer", ""]:
		BattleManager._raise_posture_ward(boss, id, false)
	assert_eq(boss.status_effects.size(), 0)


## cowir-main 39797: with the LLM on, the first pick raises a ward and the refined one another, so a boss could stand behind two.
func test_a_replaced_posture_takes_its_ward_down() -> void:
	var boss := _boss(EncounterSystem.monster_database["ice_dragon"])
	BattleManager._raise_posture_ward(boss, "fire_resist", false)
	assert_true(boss.has_status("fire_ward"), "CONTROL: the first pick raised its ward")
	BattleManager._raise_posture_ward(boss, "lightning_resist", false)
	assert_eq(boss.status_effects, ["lightning_ward"], "one ward at a time, the new posture's")
	assert_eq(boss.calculate_elemental_modifier("fire"), 1.5, "fire finds him weak again")
	BattleManager._raise_posture_ward(boss, "aggress", false)
	assert_eq(boss.status_effects.size(), 0, "a posture that wards nothing leaves nothing standing")
	boss.add_status("regen", 3)
	BattleManager._raise_posture_ward(boss, "fire_resist", false)
	assert_true(boss.has_status("regen"), "and nothing but a ward is taken down")


func test_the_refined_pick_goes_through_the_same_door() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleManager.gd")
	var at: int = src.find("func _refine_boss_intent_async(")
	var body: String = src.substr(at, src.find("\nfunc ", at + 10) - at)
	assert_true(at > 0 and "_raise_posture_ward(combatant, refined_id, false)" in body, "the model's own pick raises, and replaces, through _raise_posture_ward")
