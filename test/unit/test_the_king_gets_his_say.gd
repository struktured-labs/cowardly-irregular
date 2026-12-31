extends GutTest

## World 1's ending, read in play order (2026-12-23). The Rogue beat Mordaine by quoting a king whom only a Party Chat let you meet,
## and the Fighter walked through the portal in two scenes running while the player still stood in the throne room.

const KING := "world1_chapter9"

var _loop: Node
var _saved: Dictionary = {}
var _saved_story: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)
	for k in GameState.game_constants.keys():
		if str(k).begins_with("cutscene_flag_"):
			GameState.game_constants.erase(k)
	GameState.story_flags.clear()
	for f in ["prologue", "chapter1", "chapter2", "chapter3", "chapter4", "world1_rat_king_defeat", "world1_mordaine_secondary_unlock",
			"world1_companion_join", "world1_mordaine_watch_road", "world1_mordaine_watch_castle", "world1_mordaine_speaks"]:
		_flag("cutscene_flag_%s_complete" % f)
	_loop = load("res://src/GameLoop.gd").new()


func after_each() -> void:
	if is_instance_valid(_loop):
		_loop.free()
	GameState.game_constants = _saved
	GameState.story_flags = _saved_story


func _flag(k: String) -> void:
	GameState.game_constants[k] = true


func _castle(floor_num: int) -> String:
	_loop._current_map_id = "castle_harmonia"
	_loop._current_cave_floor = floor_num
	return _loop._get_pending_story_cutscene()


func test_the_king_speaks_on_floor_three_and_her_procedure_chains() -> void:
	assert_ne(_castle(2), KING, "not on the floor where she has just spoken")
	assert_eq(_castle(3), KING, "the king is met on the way up")
	_flag(str(_loop._CUTSCENE_COMPLETION_FLAGS[KING]))
	assert_eq(_loop._next_chained_story_cutscene(KING), "world1_mordaine_procedure", "her procedure follows without another entry")


func test_nobody_is_called_back_to_him() -> void:
	_flag("cutscene_flag_king_aldric_met")
	assert_ne(_castle(3), KING, "a player who met him in Party Chat has met him")
	GameState.game_constants.erase("cutscene_flag_king_aldric_met")
	_flag("cutscene_flag_world1_mordaine_defeated")
	assert_ne(_castle(3), KING, "and once she has fallen the moment is past")


func test_the_rogue_quotes_him_only_if_he_spoke() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_mordaine_defeat.json"))
	var arms: Array = d["steps"].filter(func(s): return s.get("flag", "") == "king_aldric_met" and s["type"] == "branch")
	assert_eq(arms.size(), 1, "the line hangs on having met him")
	assert_true("He spoke to us" in str(arms[0]["if_true"]), "met: the Rogue quotes him")
	assert_false("He spoke to us" in str(arms[0]["if_false"]), "a warp to floor four can miss him")


func test_the_portal_is_crossed_once_when_the_player_crosses_it() -> void:
	for f in ["king_aldric_met", "world1_mordaine_procedure_complete", "world1_mordaine_defeated", "world1_mordaine_defeat_complete"]:
		_flag("cutscene_flag_" + f)
	assert_eq(_castle(4), "world1_epilogue", "CONTROL: the epilogue closes the castle")
	_flag("cutscene_flag_world1_epilogue_complete")
	assert_ne(_castle(4), "world1_transition", "nobody has reached the portal yet")
	_loop._current_map_id = "suburban_overworld"
	assert_eq(_loop._get_pending_story_cutscene(), "world1_transition", "the crossing plays on arrival")
	_flag("cutscene_flag_world1_transition_complete")
	assert_eq(_loop._get_pending_story_cutscene(), "world2_prologue", "and World 2 opens")
	GameState.game_constants.erase("cutscene_flag_world1_transition_complete")
	_flag("cutscene_flag_world2_prologue_complete")
	assert_ne(_loop._get_pending_story_cutscene(), "world1_transition", "a save already living in World 2 never crosses again")
	var epilogue := FileAccess.get_file_as_string("res://data/cutscenes/world1_epilogue.json")
	assert_false("The Fighter went first" in epilogue, "he goes first once, in the crossing")


## #1373. A gate queried by hand can pass even while the actual stairs never call it.
func test_castle_stairs_clear_the_pending_scene_that_blocks_encounter_rolls() -> void:
	var probe := GDScript.new()
	probe.source_code = """
extends "res://src/GameLoop.gd"
var played := []
func _play_story_cutscene(id: String) -> bool:
	played.append(id)
	GameState.game_constants[_CUTSCENE_COMPLETION_FLAGS[id]] = true
	var following := _next_chained_story_cutscene(id)
	if following != "":
		_play_story_cutscene(following)
	return true
"""
	assert_eq(probe.reload(), OK)
	var loop = autofree(probe.new())
	loop._current_map_id = "castle_harmonia"
	GameState.game_constants.erase("cutscene_flag_world1_mordaine_speaks_complete")
	GameState.game_constants.erase("meta_skip_next_cutscene")
	var castle = autofree(loop._create_castle_scene())
	loop._exploration_scene = castle
	castle.current_floor = 2
	assert_eq(loop._get_pending_story_cutscene(), "world1_mordaine_speaks")
	castle.floor_changed.emit(2)
	assert_eq(loop.played, ["world1_mordaine_speaks"])
	assert_eq(loop._get_pending_story_cutscene(), "", "F2 steps can now roll encounters")
	castle.current_floor = 3
	castle.floor_changed.emit(3)
	assert_eq(loop.played, ["world1_mordaine_speaks", KING, "world1_mordaine_procedure"])
	assert_eq(loop._get_pending_story_cutscene(), "", "F3 steps can now roll encounters")
	castle.current_floor = 4
	castle.floor_changed.emit(4)
	assert_eq(loop.played.size(), 3, "the throne room handles its own arrival")
