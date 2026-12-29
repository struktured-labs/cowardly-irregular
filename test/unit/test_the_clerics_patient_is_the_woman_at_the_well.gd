extends GutTest

## #1255: the scene has the Cleric kneel by an old woman at the village well; the duel it opens then spoke of a man
## whose chest was failing, and the scene came back to "the room". One patient, one place.

const SCENE := "res://data/cutscenes/world1_spotlight_cleric_ch1.json"


func _duel_lines() -> Array:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	var said: Dictionary = all["cleric_survive_target"]["dialogue"]
	var out: Array = []
	for k in said:
		out.append_array(said[k])
	return out


func test_the_scene_is_about_an_old_woman_at_the_well() -> void:
	var raw := FileAccess.get_file_as_string(SCENE)
	assert_true(raw.contains("An old woman sat on the edge of the well"), "CONTROL: the scene's patient")
	assert_false(raw.contains("Something in the room"), "the well is outdoors")


func test_the_duel_is_about_her_too() -> void:
	var lines := _duel_lines()
	assert_gt(lines.size(), 5, "CONTROL: the duel's lines are read")
	var his := RegEx.create_from_string("\\b([Hh]e|[Hh]is|[Hh]im|[Vv]illager)\\b")
	for l in lines:
		assert_null(his.search(str(l)), "a different patient: %s" % l)
	assert_true("\n".join(PackedStringArray(lines)).contains("old woman"), "the duel must name the woman the scene names")


func test_the_bestiary_remembers_the_same_patient() -> void:
	var entries: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/bestiary.json"))
	assert_string_contains(entries["cleric_survive_target"]["flavor"], "old woman at the well")
