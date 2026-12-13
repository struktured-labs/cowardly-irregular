extends GutTest

## The companion's W1 join: where the gate opens, what closing it does, and what keeps it shut
## (the demo boundary, a missing or placeholder scene file, a save the migration ruled out).

const GameLoopScript := preload("res://src/GameLoop.gd")
const JOIN := "world1_companion_join"
const CAVES := ["fire_dragon_cave", "ice_dragon_cave", "lightning_dragon_cave", "shadow_dragon_cave"]
const SCRATCH := "user://companion_join_gate_test.json"

## Everything the W1 chain reads before the join, so earlier gates do not answer instead of it.
const SPINE := [
	"cutscene_flag_prologue_complete", "cutscene_flag_chapter1_complete", "cutscene_flag_chapter2_complete",
	"cutscene_flag_chapter3_complete", "cutscene_flag_chapter4_complete", "cutscene_flag_world1_bram_shield_complete",
	"talked_to_theron", "talked_to_bram_smith", "cutscene_flag_spotlight_unlocked_cleric",
	"cutscene_flag_spotlight_unlocked_fighter", "cutscene_flag_spotlight_unlocked_mage",
	"cutscene_flag_spotlight_unlocked_rogue", "cutscene_flag_spotlight_unlocked_bard",
	"cutscene_flag_rat_king_defeated", "cutscene_flag_world1_rat_king_defeat_complete",
	"cutscene_flag_world1_mordaine_secondary_unlock_complete", "cutscene_flag_world1_harmonia_after_cave_complete",
	"cutscene_flag_world1_mordaine_watch_road_complete", "cutscene_flag_world1_mordaine_watch_castle_complete",
	"cutscene_flag_world1_mordaine_speaks_complete", "cutscene_flag_world1_mordaine_procedure_complete",
]

var _state = null


func before_each() -> void:
	_state = load("res://test/unit/helpers/companion_state.gd").new()
	_state.snapshot()
	GameState.story_flags = {}
	GameState.companion = CompanionData.default_state()
	GameState.current_world = 1
	GameState.worlds_unlocked = 1


func after_each() -> void:
	_state.restore()
	if FileAccess.file_exists(SCRATCH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))


## A loop past the Rat King, standing on `map_id`, with the authored scene treated as present or not.
func _loop(map_id: String, scene_ready: bool = true, extra: Dictionary = {}) -> Node:
	var gl = GameLoopScript.new()
	add_child_autofree(gl)
	GameState.game_constants = {}
	for f in SPINE:
		GameState.game_constants[f] = true
	for k in extra:
		GameState.game_constants[k] = extra[k]
	gl._current_map_id = map_id
	gl._companion_join_scene_ready = 1 if scene_ready else 0
	return gl


func test_the_join_plays_on_entering_any_dragon_cave_after_the_rat_king() -> void:
	for cave in CAVES:
		var gl := _loop(cave)
		assert_eq(gl._get_pending_story_cutscene(), JOIN, "%s must open the join" % cave)


func test_the_join_waits_for_the_rat_king_scene() -> void:
	var gl := _loop("fire_dragon_cave", true, {"cutscene_flag_world1_rat_king_defeat_complete": false})
	assert_ne(gl._get_pending_story_cutscene(), JOIN, "no join before the Rat King's own scene has played")


func test_the_castle_is_the_fallback_only_once_all_four_dragons_are_down() -> void:
	var gl := _loop("castle_harmonia")
	gl._current_cave_floor = 1
	assert_ne(gl._get_pending_story_cutscene(), JOIN, "control: the castle alone does not open it")
	for cave in CAVES:
		GameState.set_story_flag(cave.trim_suffix("_cave") + "_defeated", true)
	assert_eq(gl._get_pending_story_cutscene(), JOIN, "all four dragons down: castle floor 1 is the fallback")


func test_other_maps_do_not_open_it() -> void:
	for map_id in ["overworld", "harmonia_village", "whispering_cave"]:
		var gl := _loop(map_id)
		assert_ne(gl._get_pending_story_cutscene(), JOIN, "%s is not a join map" % map_id)


func test_the_demo_boundary_still_ends_the_story_before_the_join() -> void:
	var open := _loop("fire_dragon_cave")
	assert_eq(open._get_pending_story_cutscene(), JOIN, "control: this state opens the join in the full game")
	var card := _loop("fire_dragon_cave", true, {"demo_mode": true})
	assert_eq(card._get_pending_story_cutscene(), "demo_end", "a demo build shows its end card, not the join")
	var done := _loop("fire_dragon_cave", true, {"demo_mode": true, "cutscene_flag_demo_end_complete": true})
	assert_eq(done._get_pending_story_cutscene(), "", "past the demo card nothing chains, the join included")


func test_no_authored_scene_means_no_gate() -> void:
	var gl := _loop("fire_dragon_cave", false)
	assert_ne(gl._get_pending_story_cutscene(), JOIN, "with no authored scene the gate is skipped, not wedged")


func test_a_missing_file_and_a_placeholder_are_both_not_authored() -> void:
	assert_false(GameLoopScript.companion_join_scene_is_authored("user://no_such_companion_scene.json"), "a missing file is not a scene")
	var f := FileAccess.open(SCRATCH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": JOIN, CompanionData.PLACEHOLDER_KEY: "stub", "steps": []}))
	f.close()
	assert_false(GameLoopScript.companion_join_scene_is_authored(SCRATCH), "a file marked as the engine placeholder must not play")
	f = FileAccess.open(SCRATCH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": JOIN, "steps": [{"type": "narration", "text": "x"}]}))
	f.close()
	assert_true(GameLoopScript.companion_join_scene_is_authored(SCRATCH), "control: an authored file is accepted")


func test_the_shipped_file_is_read_by_the_gate_it_belongs_to() -> void:
	# Whichever file is on disk, the gate's answer must agree with the reader's.
	var authored: bool = GameLoopScript.companion_join_scene_is_authored(CompanionData.JOIN_CUTSCENE_PATH)
	var gl := _loop("fire_dragon_cave")
	gl._companion_join_scene_ready = -1
	assert_eq(gl._get_pending_story_cutscene() == JOIN, authored, "the gate opens exactly when the scene on disk is authored")


func test_completing_the_scene_joins_him_and_closes_the_gate() -> void:
	var gl := _loop("fire_dragon_cave")
	var roster_before: int = GameState.player_party.size()
	assert_false(GameState.companion_joined(), "precondition: not joined")
	gl._mark_story_cutscene_complete(JOIN)
	assert_true(bool(GameState.game_constants.get(CompanionData.FLAG_JOIN_COMPLETE, false)), "the completion flag is written")
	assert_true(GameState.companion_joined(), "completion sets companion_with_party")
	assert_eq(str(GameState.companion["state"]), "with_party")
	assert_eq(str(GameState.companion["faction"]), "enemy", "he is still an encounter underneath")
	assert_eq(str(GameState.companion["faction_override"]), "party", "the override is what puts him on the party's side")
	assert_eq(GameState.player_party.size(), roster_before, "joining never adds a roster entry")
	assert_ne(gl._get_pending_story_cutscene(), JOIN, "the gate is closed once he has joined")


func test_the_migrations_verdicts_keep_the_w1_gate_shut() -> void:
	var skipped := _loop("fire_dragon_cave")
	GameState.set_story_flag(CompanionData.FLAG_ARC_SKIPPED, true)
	assert_ne(skipped._get_pending_story_cutscene(), JOIN, "a save whose arc was skipped never meets him")
	GameState.story_flags = {}
	var late := _loop("fire_dragon_cave")
	GameState.set_story_flag(CompanionData.FLAG_LATE_JOIN_PENDING, true)
	assert_ne(late._get_pending_story_cutscene(), JOIN, "a late join is owed elsewhere, not replayed in a W1 cave")
