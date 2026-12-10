extends GutTest

## An innkeeper who welcomes you "to" a named inn must name the one on the sign outside (VillageInn.inn_name).
## 2026-12-06 cowir-story: Harmonia's sign, prologue, Marta and the W6 ending all say Sleepy Slime; inside, "the Silver Harp".
## Maple Heights ("Extended Stay" vs Mom's Guest Room) and Brasston ("Brass Cog" vs The Cog & Pillow) split the same way.

const DIALOGUE_PATH := "res://data/inn_dialogue.json"
const VILLAGE_DIR := "res://src/maps/villages/"


func _norm(s: String) -> String:
	var n := s.strip_edges().to_lower()
	if n.begins_with("the "):
		n = n.substr(4)
	if n.ends_with(" inn"):
		n = n.substr(0, n.length() - 4)
	return n


## The inn a greeting welcomes you to, or "" when it names none.
func _welcomed_to(greeting: String) -> String:
	var m := RegEx.create_from_string("Welcome to (.+?)[.,!?]").search(greeting)
	return m.get_string(1) if m != null else ""


## "maple_heights" -> res://src/maps/villages/MapleHeightsVillage.gd
func _village_path(key: String) -> String:
	var camel := ""
	for part in key.split("_"):
		camel += part.capitalize()
	return VILLAGE_DIR + camel + "Village.gd"


func _signs(src: String) -> Array:
	var out: Array = []
	for m in RegEx.create_from_string("inn_name = \"([^\"]+)\"").search_all(src):
		out.append(m.get_string(1))
	return out


## One message per village whose greeting names an inn no sign in that village carries.
func _mismatches(villages: Dictionary, sources: Dictionary) -> Array:
	var out: Array = []
	for key in villages:
		var named := _welcomed_to(str((villages[key] as Dictionary).get("greeting", "")))
		if named == "":
			continue
		var signs: Array = _signs(str(sources.get(key, "")))
		var ok := false
		for s in signs:
			ok = ok or _norm(s) == _norm(named)
		if not ok:
			out.append("%s: the innkeeper welcomes you to '%s', the sign says %s" % [key, named, signs])
	return out


func test_every_inn_greeting_names_the_inn_on_its_sign() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIALOGUE_PATH))
	assert_true(data is Dictionary and (data as Dictionary).has("villages"), "inn_dialogue.json parses with a villages table")
	var villages: Dictionary = data["villages"]
	var sources := {}
	var naming := 0
	for key in villages:
		var path := _village_path(str(key))
		assert_true(FileAccess.file_exists(path), "%s has a village script at %s" % [key, path])
		sources[key] = FileAccess.get_file_as_string(path)
		assert_gt(_signs(sources[key]).size(), 0, "%s puts up an inn sign" % key)
		if _welcomed_to(str((villages[key] as Dictionary).get("greeting", ""))) != "":
			naming += 1
	assert_gte(naming, 3, "FLOOR: at least the three greetings that name their inn are checked (%d)" % naming)
	assert_eq(_mismatches(villages, sources), [], "an innkeeper names the inn the player just walked under")


func test_the_rule_sees_a_greeting_that_names_another_inn() -> void:
	var src := {"v": "\tinn.inn_name = \"Sleepy Slime Inn\"\n"}
	assert_eq(_mismatches({"v": {"greeting": "Welcome to the Silver Harp, travelers."}}, src).size(), 1, "a different name is caught")
	assert_eq(_mismatches({"v": {"greeting": "Welcome to the Sleepy Slime, travelers."}}, src).size(), 0, "the sign's name, without 'The'/'Inn', passes")
	assert_eq(_mismatches({"v": {"greeting": "Door shuts behind you. Good."}}, src).size(), 0, "a greeting that names no inn is not judged")
