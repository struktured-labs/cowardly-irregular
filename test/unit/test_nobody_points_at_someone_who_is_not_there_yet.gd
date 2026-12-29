extends GutTest

## Before the cave Kes said a man in gold armor stood by the south gate, and Sella that a woman tended the flame. Neither comes until the
## Rat King has fallen, and the quest is not offered before then: the player went to look and found nobody (read, 2026-12-27).

## [village, npc_id, quest, the masterite it is about, words only true once that one has come]
const ROWS := [
	["SandriftVillage", "caravan_master_kes", "w1_sandrift_water_on_the_road", "warden", "gold armor"],
	["GrimhollowVillage", "miner_trude", "w1_grimhollow_foremans_ledger", "arbiter", "reallocated"],
	["IronhavenVillage", "temple_keeper_sella", "w1_ironhaven_flame_speaks_wrong", "curator", "a woman tending it"],
]

var _constants: Dictionary = {}
var _story: Dictionary = {}
var _quests: Dictionary = {}


func before_each() -> void:
	_constants = GameState.game_constants.duplicate(true)
	_story = GameState.story_flags.duplicate(true)
	_quests = GameState.quests.duplicate(true)
	GameState.story_flags = {}
	GameState.quests = {}
	GameState.game_constants["dungeon_flags"] = {}
	GameState.game_constants.erase("cutscene_flag_rat_king_defeated")
	for row in ROWS:
		GameState.game_constants.erase("cutscene_flag_w1_%s_defeated" % row[3])


func after_each() -> void:
	GameState.game_constants = _constants
	GameState.story_flags = _story
	GameState.quests = _quests


## [what the giver says, whether the one it is about stands there]
func _visit(row: Array) -> Array:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load("res://src/maps/villages/%s.gd" % row[0]) as GDScript).new()
	vp.add_child(v)
	var said := ""
	var here := false
	for n in v.npcs.get_children():
		if str(n.get("npc_id")) == row[1]:
			said = "\n".join(n.dialogue_lines)
		if n is MasteriteEncounter and n.archetype == row[3]:
			here = n.visible
	return [said, here]


func test_the_trouble_is_told_exactly_when_it_is_there() -> void:
	for row in ROWS:
		var before := _visit(row)
		assert_gt(str(before[0]).length(), 0, "CONTROL: %s is in %s" % [row[1], row[0]])
		assert_false(before[1], "CONTROL: before the cave the %s is not there" % row[3])
		assert_false(QuestSystem.is_offerable(row[2]), "CONTROL: nor is the quest offered")
		assert_false(str(before[0]).contains(row[4]), "%s does not speak of it yet" % row[1])
	GameState.game_constants["cutscene_flag_rat_king_defeated"] = true
	GameState.game_constants["dungeon_flags"] = {"cave_rat_king_defeated": true}
	for row in ROWS:
		var after := _visit(row)
		assert_true(after[1], "CONTROL: after the cave the %s is there" % row[3])
		assert_true(QuestSystem.is_offerable(row[2]), "CONTROL: and the quest is offered")
		assert_true(str(after[0]).contains(row[4]), "%s tells the party" % row[1])
