extends GutTest
## 2026-12-22 (cowir-story): after World 2 ended, Surplus Ray still warned "The Coordinator will find you within the day" and Reg still asked if you had met her.

const FLAG := "cutscene_flag_chapter11_complete"
const WARNINGS := {"Surplus Ray": "will find you within the day", "Mail Carrier Reg": "met the Coordinator yet"}

var _had: bool
var _was: Variant


func before_each() -> void:
	_had = GameState.game_constants.has(FLAG)
	_was = GameState.game_constants.get(FLAG)


func after_each() -> void:
	if _had:
		GameState.game_constants[FLAG] = _was
	else:
		GameState.game_constants.erase(FLAG)


## The lines each named villager holds in a freshly built Maple Heights.
func _lines(over: bool) -> Dictionary:
	GameState.game_constants[FLAG] = over
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var village: Node = load("res://src/maps/villages/MapleHeightsVillage.gd").new()
	vp.add_child(village)
	var out := {}
	for n in village.find_children("*", "", true, false):
		if n is OverworldNPC and WARNINGS.has(n.npc_name):
			out[n.npc_name] = " | ".join(PackedStringArray(n.dialogue_lines))
	return out


func test_the_warning_stops_once_she_is_gone() -> void:
	var before := _lines(false)
	var after := _lines(true)
	for who in WARNINGS:
		assert_true(str(before.get(who, "")).contains(WARNINGS[who]), "CONTROL: %s warns about her while she is in charge" % who)
		assert_ne(str(after.get(who, "")), "", "CONTROL: %s is still in the village afterwards" % who)
		assert_false(str(after.get(who, "")).contains(WARNINGS[who]), "%s still warns about a Coordinator who is gone" % who)
		assert_true(str(after.get(who, "")).contains("Coordinator"), "%s has noticed she is gone" % who)


func test_chapter_eleven_sets_the_flag_the_village_reads() -> void:
	var scene: String = FileAccess.get_file_as_string("res://data/cutscenes/world2_chapter11.json")
	assert_true(scene.contains("\"" + FLAG.trim_prefix("cutscene_flag_") + "\""), "the scene after the Coordinator sets chapter11_complete")
