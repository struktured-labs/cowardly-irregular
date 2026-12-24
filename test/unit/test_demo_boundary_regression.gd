extends GutTest

## Where a demo build stops. It was the Rat King (2026-08-26); struktured moved it on 2026-12-23 to "the first moment of World 2":
## the party steps through the portal, world2_prologue plays, then the card, then the title screen.
##
## OFF by default. A demo gate that leaked into normal play would be worse than not having one, so that case is pinned first.
##
## _get_pending_story_cutscene() takes NO arguments and reads GameState: these seed the autoload and restore it in after_each,
## because a leaked flag rewrites the story queue for every later test file.

const GameLoopScript := preload("res://src/GameLoop.gd")
const SEEN := "cutscene_flag_demo_end_world2_complete"

## A real save that has just arrived: World 1's spine is complete, and so is the crossing.
const ARRIVED := [
	"cutscene_flag_prologue_complete", "cutscene_flag_chapter1_complete", "cutscene_flag_chapter2_complete",
	"cutscene_flag_chapter3_complete", "cutscene_flag_chapter4_complete", "cutscene_flag_chapter9_complete",
	"cutscene_flag_world1_bram_shield_complete", "talked_to_theron", "talked_to_bram_smith",
	"cutscene_flag_spotlight_unlocked_cleric", "cutscene_flag_spotlight_unlocked_fighter",
	"cutscene_flag_spotlight_unlocked_mage", "cutscene_flag_spotlight_unlocked_rogue", "cutscene_flag_spotlight_unlocked_bard",
	"cutscene_flag_rat_king_defeated", "cutscene_flag_world1_rat_king_defeat_complete",
	"cutscene_flag_world1_mordaine_secondary_unlock_complete", "cutscene_flag_world1_harmonia_after_cave_complete",
	"cutscene_flag_world1_companion_join_complete", "cutscene_flag_world1_mordaine_watch_road_complete",
	"cutscene_flag_world1_mordaine_watch_castle_complete", "cutscene_flag_world1_mordaine_speaks_complete",
	"cutscene_flag_king_aldric_met", "cutscene_flag_world1_mordaine_procedure_complete",
	"cutscene_flag_world1_mordaine_defeated", "cutscene_flag_world1_mordaine_defeat_complete",
	"cutscene_flag_world1_epilogue_complete", "cutscene_flag_world1_transition_complete",
	"cutscene_flag_world2_prologue_complete",
]
const WORLD2_MAPS := ["suburban_overworld", "maple_heights_village", "suburban_underground"]

var _saved: Dictionary = {}
var _saved_story: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)
	for k in GameState.game_constants.keys():
		if str(k).begins_with("cutscene_flag_"):
			GameState.game_constants.erase(k)
	GameState.story_flags.clear()
	GameState.game_constants.erase("demo_mode")


func after_each() -> void:
	GameState.game_constants = _saved
	GameState.story_flags = _saved_story


func _loop(demo: bool, map_id: String, extra: Dictionary = {}) -> Node:
	var gl = GameLoopScript.new()
	autofree(gl)
	GameState.game_constants["demo_mode"] = demo
	for f in ARRIVED:
		GameState.game_constants[f] = true
	for k in extra:
		GameState.game_constants[k] = extra[k]
	gl._current_map_id = map_id
	return gl


func test_demo_mode_is_off_by_default() -> void:
	var gl = GameLoopScript.new()
	autofree(gl)
	assert_false(gl._demo_mode(), "demo_mode must default OFF — a leaked boundary truncates the real game")
	GameState.game_constants["demo_mode"] = true
	assert_true(gl._demo_mode(), "CONTROL: the constant turns it on")


func test_the_full_game_goes_on_into_maple_heights() -> void:
	assert_eq(_loop(false, "maple_heights_village")._get_pending_story_cutscene(), "world2_chapter1", "a normal build never meets the card")


func test_the_demo_does_not_stop_at_the_rat_king() -> void:
	var gl := _loop(true, "overworld", {"cutscene_flag_chapter4_complete": false, "cutscene_flag_world2_prologue_complete": false,
		"cutscene_flag_world1_mordaine_defeated": false, "cutscene_flag_world1_mordaine_defeat_complete": false,
		"cutscene_flag_world1_epilogue_complete": false})
	assert_eq(gl._get_pending_story_cutscene(), "world1_chapter4", "World 1 goes on after him")


func test_the_arrival_plays_and_then_the_card() -> void:
	var gl := _loop(true, "suburban_overworld", {"cutscene_flag_world1_transition_complete": false, "cutscene_flag_world2_prologue_complete": false})
	var order: Array = []
	for i in 4:
		var id: String = gl._get_pending_story_cutscene()
		order.append(id)
		if id == "":
			break
		GameState.game_constants[str(gl._CUTSCENE_COMPLETION_FLAGS[id])] = true
	assert_eq(order, ["world1_transition", "world2_prologue", "demo_end", ""], "the crossing, the arrival, the card, and then nothing")


func test_the_chain_is_long_enough_to_reach_the_card() -> void:
	var gl := _loop(true, "suburban_overworld")
	gl._story_chain_depth = 1  # the crossing has already chained the arrival
	assert_eq(gl._next_chained_story_cutscene("world2_prologue"), "demo_end", "the card follows the arrival without another map entry")


func test_no_world_two_story_starts_after_the_card() -> void:
	for map_id in WORLD2_MAPS:
		var gl := _loop(true, map_id, {SEEN: true})
		assert_eq(gl._get_pending_story_cutscene(), "", "story started on %s after the demo ended" % map_id)
	assert_ne(_loop(false, "maple_heights_village", {SEEN: true})._get_pending_story_cutscene(), "", "CONTROL: the full game has a scene waiting there")


## The card says World 1 is still open to finish.
func test_a_player_who_goes_back_still_gets_a_masterites_goodbye() -> void:
	var gl := _loop(true, "sandrift_village", {SEEN: true})
	assert_eq(gl._get_pending_story_cutscene(), "", "CONTROL: nothing waits in Sandrift")
	GameState.set_story_flag("w1_warden_defeated", true)
	assert_eq(gl._get_pending_story_cutscene(), "world1_warden_defeat", "beaten after the demo's end, he still says goodbye")
	gl._current_map_id = "maple_heights_village"
	assert_eq(gl._get_pending_story_cutscene(), "", "and that opens nothing in World 2")


func test_a_save_that_saw_the_old_card_gets_the_new_one() -> void:
	assert_eq(_loop(true, "suburban_overworld", {"cutscene_flag_demo_end_complete": true})._get_pending_story_cutscene(), "demo_end",
		"the alpha's Rat King card must not swallow this one")


func test_the_card_ships_and_promises_only_what_is_true() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/demo_end.json"))
	assert_eq(str(d.get("id", "")), "demo_end", "its id must match the gate's return value")
	var said := JSON.stringify(d)
	assert_false("Rat King" in said, "the demo no longer ends there")
	assert_false("full game" in said, "whether demo saves carry over is not decided")
	assert_eq(str((GameLoopScript as GDScript).get_script_constant_map()["_CUTSCENE_COMPLETION_FLAGS"]["demo_end"]), SEEN, "the map writes the flag the gate reads")


## cowir-main, 2026-12-23: the changed world must be on screen for a few seconds before the card says anything.
func test_the_street_and_the_new_clothes_are_seen_first() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/demo_end.json"))
	assert_eq(str(d.get("presentation", "")), "staged", "it plays on the live street, not over a painting")
	assert_true(bool(d.get("keep_music", false)), "with the town's own music")
	var jobs: Array = []
	var held := 0.0
	for step in d["steps"]:
		if step["type"] == "narration":
			break
		if step["type"] == "spawn_actor":
			jobs.append(step["job"])
		if step["type"] == "wait":
			held += float(step["duration"])
	jobs.sort()
	assert_eq(jobs, ["bard", "cleric", "fighter", "mage", "rogue"], "all five stand there")
	assert_gte(held, 3.0, "for at least three seconds before the first word")
	for job in jobs:
		assert_true(FileAccess.file_exists("res://assets/sprites/jobs/%s/overworld_suburban.png" % job), "%s has World 2 clothes" % job)
