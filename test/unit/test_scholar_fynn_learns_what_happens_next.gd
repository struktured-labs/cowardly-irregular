extends GutTest

## Fynn of Frosthold says nobody remembers what happens once all four dragons are beaten. Beat them, and he said it again.

const DRAGONS := ["fire_dragon_defeated", "ice_dragon_defeated", "lightning_dragon_defeated", "shadow_dragon_defeated"]

var _constants: Dictionary = {}
var _story: Dictionary = {}


func before_each() -> void:
	_constants = GameState.game_constants.duplicate(true)
	_story = GameState.story_flags.duplicate(true)
	GameState.story_flags = {}
	for flag in DRAGONS:
		GameState.game_constants.erase(flag)
		GameState.game_constants.erase("cutscene_flag_" + flag)


func after_each() -> void:
	GameState.game_constants = _constants
	GameState.story_flags = _story


func _fynn(beaten: Array) -> String:
	var dflags := {}
	for flag in beaten:
		dflags[flag] = true
	GameState.game_constants["dungeon_flags"] = dflags
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load("res://src/maps/villages/FrostholdVillage.gd") as GDScript).new()
	vp.add_child(v)
	for n in v.npcs.get_children():
		if str(n.get("npc_name")) == "Scholar Fynn":
			return "\n".join(n.dialogue_lines)
	return ""


func test_he_changes_his_mind_on_the_fourth_dragon_and_not_before() -> void:
	var at_first := _fynn([])
	assert_string_contains(at_first, "nobody remembers what happens next", "CONTROL: his old line")
	for i in DRAGONS.size():
		var three := DRAGONS.duplicate()
		three.remove_at(i)
		assert_eq(_fynn(three), at_first, "three are not four (%s still lives)" % DRAGONS[i])
	assert_string_contains(_fynn(DRAGONS), "A castle opens!")
