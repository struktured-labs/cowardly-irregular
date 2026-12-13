extends GutTest

## Regression 2026-12-13: after_cave cast "child_mother" (speaker "Child's mother") as young_man, a moustached man.
## An actor id that names a gender must not wear the opposite half of a paired villager sheet.

const DIR := "res://data/cutscenes"
const FEMALE_WORDS := ["mother", "wife", "woman", "girl", "granny", "grandma", "aunt", "sister", "daughter", "queen", "lady", "widow"]
const MALE_WORDS := ["father", "husband", "man", "boy", "grandpa", "uncle", "brother", "son", "king", "lord"]
const FEMALE_SHEETS := ["young_woman", "old_woman", "noblewoman", "queen"]
const MALE_SHEETS := ["young_man", "old_man", "noble", "king"]


func _words(id: String) -> Array:
	return Array(id.to_lower().split("_", false))


func _miscast(id: String, archetype: String) -> bool:
	var w := _words(id)
	var female := FEMALE_WORDS.any(func(x): return x in w)
	var male := MALE_WORDS.any(func(x): return x in w)
	if female and not male:
		return archetype in MALE_SHEETS
	if male and not female:
		return archetype in FEMALE_SHEETS
	return false


func _npc_spawns() -> Array:
	var out := []
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/" + f))
		if typeof(d) != TYPE_DICTIONARY:
			continue
		for s in d.get("steps", []):
			if typeof(s) == TYPE_DICTIONARY and str(s.get("type", "")) == "spawn_actor" and str(s.get("kind", "")) == "npc":
				out.append([f, str(s.get("id", "")), str(s.get("archetype", ""))])
	return out


func test_the_detector_flags_a_mother_in_a_mans_sheet() -> void:
	assert_true(_miscast("child_mother", "young_man"), "CONTROL: the shipped defect must read as miscast")
	assert_true(_miscast("old_king", "queen"), "CONTROL: the male direction must read as miscast too")


func test_the_detector_passes_a_true_cast_and_an_ungendered_id() -> void:
	assert_false(_miscast("child_mother", "young_woman"))
	assert_false(_miscast("pump_villager", "young_man"))
	assert_false(_miscast("woman_and_son", "young_man"), "an id naming both is not judged")
	assert_false(_miscast("mother", "child"), "an unpaired sheet is not judged")


func test_no_staged_actor_wears_the_other_half_of_a_paired_sheet() -> void:
	var spawns := _npc_spawns()
	assert_gt(spawns.size(), 0, "the cutscene corpus must yield npc spawns, or this guard judges nothing")
	var bad := []
	for s in spawns:
		if _miscast(s[1], s[2]):
			bad.append("%s %s as %s" % s)
	assert_eq(bad, [], "these actors are cast as the opposite of what their id says: %s" % [bad])
