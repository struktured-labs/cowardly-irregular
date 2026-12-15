extends GutTest

## A masterite never tells the party how many wardens, arbiters, curators or tempos it has beaten: most of those fights are village encounters, so the number is the player's route, not a fact a line can state.
## Regression 2026-12-15 cowir-story: the Arbiter of Efficiency (W4) opened with "You have defeated two wardens and one arbiter", false on any route that reaches it.

const CUTSCENES := "res://data/cutscenes"
const BOSSES := "res://data/boss_dialogue.json"
const NUMBER := "(one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|a dozen|\\d+)"
const ROLE := "(wardens?|arbiters?|curators?|tempos?|masterites?)"
const VERB := "(defeated|beaten|bested|felled|overcome|broken|outlasted)"


func _counts(text: String) -> bool:
	var re := RegEx.create_from_string("(?i)\\b" + VERB + "\\s+" + NUMBER + "\\s+" + ROLE + "\\b")
	return re.search(text) != null


## The display names boss_dialogue.json gives every masterite_* boss.
func _masterite_names() -> Array:
	var out: Array = []
	var doc = JSON.parse_string(FileAccess.get_file_as_string(BOSSES))
	var bosses: Dictionary = doc.get("bosses", doc) if doc is Dictionary else {}
	for id in bosses:
		if str(id).begins_with("masterite_") and bosses[id] is Dictionary:
			out.append(str(bosses[id].get("display_name", "")))
	return out


## [scene, speaker, text] for every line in every cutscene file.
func _lines() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(CUTSCENES):
		if f.ends_with(".json"):
			_walk(JSON.parse_string(FileAccess.get_file_as_string(CUTSCENES.path_join(f))), f.get_basename(), out)
	return out


func _walk(o, scene: String, out: Array) -> void:
	if o is Dictionary:
		if o.get("speaker") is String and o.get("text") is String:
			out.append([scene, o["speaker"], o["text"]])
		for v in o.values():
			_walk(v, scene, out)
	elif o is Array:
		for v in o:
			_walk(v, scene, out)


func test_the_count_check_sees_a_count() -> void:
	assert_true(_counts("Your output is below standard. You have defeated two wardens and one arbiter."), "CONTROL: the line this guard was written for is a count")
	assert_true(_counts("You have bested 3 curators."), "CONTROL: a digit is a count")
	assert_false(_counts("Your output is below standard. I have reviewed your file."), "CONTROL: a line with no count passes")
	assert_false(_counts("Two Masterites. Different worlds, different roles."), "CONTROL: naming a number of masterites is not counting the party's wins")


func test_no_masterite_counts_the_fights_the_party_has_won() -> void:
	var names := _masterite_names()
	assert_eq(names.size(), 24, "FLOOR: every world's four masterites are read from boss_dialogue.json: %s" % [names])
	var spoken := 0
	var bad: Array = []
	for row in _lines():
		if names.has(row[1]):
			spoken += 1
			if _counts(row[2]):
				bad.append("%s / %s: %s" % row)
	assert_gt(spoken, 300, "FLOOR: the masterites' scene lines are read (%d)" % spoken)
	assert_eq(bad, [], "a masterite states how many of them the party has beaten, which the route decides")
