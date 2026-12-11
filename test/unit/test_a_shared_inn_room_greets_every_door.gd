extends GutTest

## When two inn signs in one village open the same inn room, its greeting is heard through both doors, so it names both.
## 2026-12-10 cowir-story: Ironhaven's Ironclad Inn and Miner's Tavern both enter inn_interior; the tavern door was greeted "Inn's above the forge".

const DIALOGUE_PATH := "res://data/inn_dialogue.json"
const VILLAGE_DIR := "res://src/maps/villages/"


func _norm(s: String) -> String:
	var n := s.strip_edges().to_lower()
	if n.begins_with("the "):
		n = n.substr(4)
	return n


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


## A village that routes any inn elsewhere is not a shared room; this rule stays out of it.
func _shares_one_room(src: String) -> bool:
	return not src.contains("interior_target =")


## One message per sign a shared room's greeting leaves unnamed.
func _unnamed(villages: Dictionary, sources: Dictionary) -> Array:
	var out: Array = []
	for key in villages:
		var src := str(sources.get(key, ""))
		var signs := _signs(src)
		if signs.size() < 2 or not _shares_one_room(src):
			continue
		var greeting := _norm(str((villages[key] as Dictionary).get("greeting", "")))
		for s in signs:
			if not greeting.contains(_norm(s)):
				out.append("%s: a player who came in under '%s' is greeted without it" % [key, s])
	return out


func test_every_door_into_a_shared_inn_room_is_named_in_its_greeting() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIALOGUE_PATH))
	assert_true(data is Dictionary and (data as Dictionary).has("villages"), "inn_dialogue.json parses with a villages table")
	var villages: Dictionary = data["villages"]
	var sources := {}
	var shared := 0
	for key in villages:
		var path := _village_path(str(key))
		assert_true(FileAccess.file_exists(path), "%s has a village script at %s" % [key, path])
		sources[key] = FileAccess.get_file_as_string(path)
		if _signs(sources[key]).size() > 1 and _shares_one_room(sources[key]):
			shared += 1
	assert_gte(shared, 1, "FLOOR: Ironhaven's two signs into one room are found (%d shared rooms)" % shared)
	assert_eq(_unnamed(villages, sources), [], "a shared inn room names every sign that leads into it")


func test_the_rule_sees_a_door_left_unnamed() -> void:
	var two := {"v": "\tinn.inn_name = \"Ironclad Inn\"\n\ttavern.inn_name = \"Miner's Tavern\"\n"}
	assert_eq(_unnamed({"v": {"greeting": "Inn's above the forge."}}, two).size(), 2, "a greeting naming neither door is caught twice")
	assert_eq(_unnamed({"v": {"greeting": "Welcome to the Ironclad Inn."}}, two).size(), 1, "naming one door leaves the other caught")
	assert_eq(_unnamed({"v": {"greeting": "Ironclad Inn, Miner's Tavern: same beds."}}, two).size(), 0, "naming both passes")
	var one := {"v": "\tinn.inn_name = \"Oasis Inn\"\n"}
	assert_eq(_unnamed({"v": {"greeting": "Door shuts behind you."}}, one).size(), 0, "a single sign is not judged")
	var routed := {"v": two["v"] + "\ttavern.interior_target = \"tavern_interior\"\n"}
	assert_eq(_unnamed({"v": {"greeting": "Inn's above the forge."}}, routed).size(), 0, "a sign routed to its own room is not a shared room")
