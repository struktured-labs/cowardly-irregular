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
