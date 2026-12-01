extends GutTest

## Every named boss signature (boss_dialogue.<boss>.signatures) must be a posture some scripted_intent's bias leans into.

const DATA_PATH := "res://data/boss_dialogue.json"


func _data() -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	assert_true(parsed is Dictionary, "CONTROL: boss_dialogue.json parses")
	return parsed if parsed is Dictionary else {}


func _signature_ids(boss: Dictionary) -> Array:
	var out: Array = []
	var sigs = boss.get("signatures", {})
	if sigs is Dictionary:
		for k in sigs:
			if not str(k).begins_with("_"):
				out.append(str(k))
	return out


func _biased_abilities(boss: Dictionary) -> Array:
	var out: Array = []
	for it in boss.get("scripted_intents", []):
		if it is Dictionary and it.get("bias") is Dictionary:
			for a in it["bias"]:
				out.append(str(a))
	return out


func test_every_named_signature_has_a_posture_that_leans_into_it() -> void:
	var data := _data()
	var checked := 0
	var missing: Array[String] = []
	for boss_id in data:
		if not (data[boss_id] is Dictionary):
			continue
		var boss: Dictionary = data[boss_id]
		var biased := _biased_abilities(boss)
		for sig in _signature_ids(boss):
			checked += 1
			if not biased.has(sig):
				missing.append("%s.%s" % [boss_id, sig])
	assert_true(_signature_ids(data.get("pyrroth", {})).size() >= 3, "CONTROL: Pyrroth names his three signatures, so this checks a real kit")
	assert_gt(checked, 0, "CONTROL: no boss names a signature, so this checked nothing")
	assert_eq(missing, [] as Array[String], "a named signature no posture leans into (add a scripted_intent with a bias on it): %s" % ", ".join(missing))


func test_a_signature_posture_speaks_when_adopted() -> void:
	var boss: Dictionary = _data().get("pyrroth", {})
	var sigs := _signature_ids(boss)
	assert_gt(sigs.size(), 0, "CONTROL: Pyrroth names signatures")
	for it in boss.get("scripted_intents", []):
		if not (it is Dictionary and it.get("bias") is Dictionary):
			continue
		for a in it["bias"]:
			if sigs.has(str(a)):
				assert_gt((it.get("taunt_lines", []) as Array).size(), 0, "pyrroth intent '%s' leans into %s but has no line to say so" % [it.get("id"), a])


func _pyrroth() -> Combatant:
	var row: Dictionary = EncounterSystem.monster_database.get("fire_dragon", {})
	var c := Combatant.new()
	c.initialize({"name": "Pyrroth", "max_hp": 5000, "max_mp": 200, "attack": 100, "defense": 100, "magic": 100,
		"magic_defense": 100, "speed": 16})
	add_child_autofree(c)
	c.job = {"abilities": (row.get("abilities", []) as Array).duplicate()}
	c.set_meta("monster_type", "fire_dragon")
	c.current_mp = c.max_mp
	return c


## Share of fresh first turns on which Pyrroth starts charging his ultimate, under `intent`.
func _charge_share(intent: String, rolls: int = 600) -> float:
	var bm: Node = get_node("/root/BattleManager")
	var hero := Combatant.new()
	hero.initialize({"name": "H", "max_hp": 999, "max_mp": 0, "attack": 1, "defense": 1, "magic": 1, "magic_defense": 1, "speed": 1})
	add_child_autofree(hero)
	var boss := _pyrroth()
	boss.set_meta("llm_intent", intent)
	seed(20261130)
	var charged := 0
	for _i in range(rolls):
		if boss.has_meta("_ult"):
			boss.remove_meta("_ult")
		if str(bm._ultimate_action(boss, [hero], true).get("type", "")) == "charge":
			charged += 1
	return float(charged) / float(rolls)


func test_the_eruption_posture_winds_up_magma_more_often() -> void:
	var bm: Node = get_node("/root/BattleManager")
	assert_true(bm.has_method("_ultimate_action") and bm.has_method("_intent_ability_bias"), "CONTROL: the ultimate clock and the intent bias exist")
	var boss := _pyrroth()
	assert_eq(str(bm._ultimate_ability_of(boss).get("id", "")), "magma_eruption", "CONTROL: Magma Eruption is Pyrroth's ultimate")
	var plain := _charge_share("")
	var other := _charge_share("guard_scales")
	var eruption := _charge_share("eruption")
	assert_gt(plain, 0.2, "CONTROL: with no posture he still winds it up (%.2f)" % plain)
	assert_almost_eq(other, plain, 0.06, "CONTROL: a posture that does not name it leaves the odds alone")
	for it in _data().get("pyrroth", {}).get("scripted_intents", []):
		if it is Dictionary and str(it.get("id", "")) == "guard_scales":
			assert_false((it.get("bias", {}) as Dictionary).has("magma_eruption"), "CONTROL: guard_scales does not name Magma Eruption, so it is a fair untouched posture")
	assert_gt(eruption, plain + 0.1, "the eruption posture must make the glow turn come more often (%.2f vs %.2f)" % [eruption, plain])
