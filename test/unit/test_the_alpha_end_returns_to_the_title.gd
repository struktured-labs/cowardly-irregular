extends GutTest

## After the END OF THE ALPHA card, a demo build used to drop the player back into the Whispering
## Cave, where the deferred Spotlight Unlocked tip then fired (demo 2026-11-30). The card should
## return to the title instead, without wiping the save or GameState flags.

const GameLoopScript := preload("res://src/GameLoop.gd")

const PRE_BOUNDARY_FLAGS := [
	"cutscene_flag_prologue_complete", "cutscene_flag_chapter1_complete",
	"cutscene_flag_chapter2_complete", "cutscene_flag_chapter3_complete",
	"cutscene_flag_world1_bram_shield_complete", "talked_to_theron", "talked_to_bram_smith",
	"cutscene_flag_spotlight_unlocked_cleric", "cutscene_flag_spotlight_unlocked_fighter",
	"cutscene_flag_spotlight_unlocked_mage", "cutscene_flag_spotlight_unlocked_rogue",
]

var _saved: Dictionary = {}
var _have_gs: bool = false


func before_each() -> void:
	_have_gs = GameState != null and "game_constants" in GameState
	if _have_gs:
		_saved = GameState.game_constants.duplicate(true)


func after_each() -> void:
	if _have_gs:
		GameState.game_constants = _saved.duplicate(true)


func _loop(demo: bool, extra: Dictionary = {}) -> Node:
	var gl = GameLoopScript.new()
	add_child_autofree(gl)
	GameState.game_constants["demo_mode"] = demo
	for f in PRE_BOUNDARY_FLAGS:
		GameState.game_constants[f] = true
	GameState.game_constants["cutscene_flag_rat_king_defeated"] = true
	GameState.game_constants["cutscene_flag_world1_rat_king_defeat_complete"] = true
	for k in extra:
		GameState.game_constants[k] = extra[k]
	return gl


func test_the_finished_handler_returns_to_title_after_the_card() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	assert_gt(src.length(), 1000, "CONTROL: read a real file")
	assert_true(src.contains('if cutscene_id == "demo_end" and _demo_mode():'),
		"the cutscene-finished handler must branch on the demo end card")
	assert_true(src.contains("_return_to_title_after_demo_end()"),
		"and that branch must return to the title")
	# The resume path is what fired Spotlight Unlocked; the demo-end branch must come first.
	var fin := src.find('if cutscene_id == "demo_end" and _demo_mode():')
	var resume := src.find("_resume_exploration_after_cutscene()", fin)
	assert_gt(fin, 0, "CONTROL: found the demo-end branch")
	assert_gt(resume, fin, "the title return must run before exploration would resume")


func test_returning_to_title_does_not_wipe_progress() -> void:
	var gl := _loop(true, {"cutscene_flag_demo_end_world2_complete": true})
	gl._pending_spotlight_unlock_toast = "rogue"
	gl._current_map_id = "whispering_cave"
	# A dummy exploration scene so the teardown path has something to free.
	var cave := Node.new()
	cave.name = "WhisperingCaveStub"
	gl.add_child(cave)
	gl._exploration_scene = cave
	gl._return_to_title_after_demo_end()
	await get_tree().process_frame
	assert_eq(gl.current_state, gl.LoopState.TITLE, "after the card the loop must be on the title screen")
	assert_true(is_instance_valid(gl._title_screen), "the title screen must be showing")
	assert_eq(gl._pending_spotlight_unlock_toast, "", "the Spotlight Unlocked tip must not be left to fire")
	assert_true(bool(GameState.game_constants.get("cutscene_flag_demo_end_world2_complete", false)), "the demo-end flag stays set")
	assert_true(bool(GameState.game_constants.get("cutscene_flag_rat_king_defeated", false)), "the Rat King flag stays set")
	assert_true(bool(GameState.game_constants.get("demo_mode", false)), "demo_mode is not cleared")
	assert_eq(gl.party.size(), 0, "the in-memory party is dropped the way Quit to Title drops it")
	assert_true(gl._exploration_scene == null or not is_instance_valid(gl._exploration_scene),
		"the cave scene must be torn down so the player is not left in it")


func test_a_non_demo_build_does_not_take_the_title_path() -> void:
	var gl := _loop(false)
	# The helper is only called from the demo_end branch, which is also gated on _demo_mode().
	assert_false(gl._demo_mode(), "CONTROL: this is a normal build")
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	assert_true(src.contains("cutscene_id == \"demo_end\" and _demo_mode()"),
		"a normal build is excluded from the title return by _demo_mode()")


## The last card says "The story will wait for you here, on the sidewalk" and nothing was saved there (2026-12-28).
func test_the_party_is_saved_where_it_stands_before_the_title() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var from := src.find("func _return_to_title_after_demo_end()")
	var body := src.substr(from, src.find("\nfunc ", from + 10) - from)
	var state := body.find("current_state = LoopState.EXPLORATION")
	assert_gt(state, 0, "a save is refused mid-cutscene, so the scene ends first")
	assert_gt(body.find("SaveSystem.auto_save()"), state, "then it saves")
	var synced := body.find("_sync_party_to_game_state()")
	assert_true(synced > 0 and synced < body.find("SaveSystem.auto_save()"), "the live party reaches the save's own check first: a new game that never opened the menu was refused as having no party")
	assert_true(body.contains("after_saved(SaveSystem.AUTO_SAVE_SLOT, leave)"), "the title waits until it is really stored, in a browser too")
	assert_true(body.contains("save_failed.connect(leave"), "and still comes when a browser refuses")
	assert_false(body.contains("party.clear()"), "nothing is taken down before that")


func test_a_demo_player_goes_back_but_not_on() -> void:
	var gl := _loop(true, {"cutscene_flag_demo_end_world2_complete": true})
	gl._current_map_id = "suburban_overworld"
	assert_true(gl._demo_stops_before("maple_heights_village"), "into World 2's town: the card again")
	assert_true(gl._demo_stops_before("steampunk_overworld"), "nor to another world")
	assert_false(gl._demo_stops_before("overworld"), "back through the portal: yes")
	gl._current_map_id = "overworld"
	assert_false(gl._demo_stops_before("suburban_overworld"), "and to the street again")
	GameState.game_constants["demo_mode"] = false
	gl._current_map_id = "suburban_overworld"
	assert_false(gl._demo_stops_before("maple_heights_village"), "the full game stops nobody")


func test_the_card_and_the_code_agree() -> void:
	var card := FileAccess.get_file_as_string("res://data/cutscenes/demo_end.json")
	assert_true(card.contains("Your saves are safe") and card.contains("wait for you here"), "CONTROL: the promise is still made")
	assert_true(FileAccess.get_file_as_string("res://src/exploration/SuburbanOverworld.gd").contains("portal_trans.target_map = \"overworld\""), "and the way back to World 1 stands")
