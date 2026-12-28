extends GutTest

## One person in each dragon village said a word about their dragon's fall. The youngest there now has something to say as well.

## [village, who, the dragon's flag]
const ROWS := [
	["FrostholdVillage", "Child Lumi", "ice_dragon_defeated"],
	["GrimhollowVillage", "Creepy Child Wednesday", "shadow_dragon_defeated"],
	["SandriftVillage", "Young Adventurer Kit", "lightning_dragon_defeated"],
	["IronhavenVillage", "Apprentice Bolt", "fire_dragon_defeated"],
]

var _saved_constants: Dictionary = {}
var _saved_story: Dictionary = {}
var _saved_phase: float = 0.0


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)
	_saved_phase = GameState.day_phase
	GameState.day_phase = 0.30
	GameState.story_flags = {}
	GameState.game_constants["dungeon_flags"] = {}
	for row in ROWS:
		GameState.game_constants.erase(row[2])
		GameState.game_constants.erase("cutscene_flag_" + row[2])
	GameState.game_constants.erase("cutscene_flag_rat_king_defeated")


func after_each() -> void:
	GameState.game_constants = _saved_constants
	GameState.story_flags = _saved_story
	GameState.day_phase = _saved_phase


func _lines(village: String, who: String) -> Array:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load("res://src/maps/villages/%s.gd" % village) as GDScript).new()
	vp.add_child(v)
	for n in v.npcs.get_children():
		if str(n.get("npc_name")) == who:
			return Array(n.dialogue_lines).duplicate()
	return []


func test_each_says_something_new_once_the_dragon_has_fallen() -> void:
	for row in ROWS:
		var at_first := _lines(row[0], row[1])
		assert_gt(at_first.size(), 0, "CONTROL: %s is in %s by day" % [row[1], row[0]])
		GameState.game_constants["cutscene_flag_rat_king_defeated"] = true
		var after_cave := _lines(row[0], row[1])
		assert_ne(after_cave, at_first, "CONTROL: %s still notices the cave" % row[1])
		GameState.game_constants["cutscene_flag_" + row[2]] = true
		var after_dragon := _lines(row[0], row[1])
		assert_gt(after_dragon.size(), 0, "%s still has something to say" % row[1])
		assert_ne(after_dragon, after_cave, "%s noticed the dragon is gone" % row[1])
		GameState.game_constants.erase("cutscene_flag_rat_king_defeated")
