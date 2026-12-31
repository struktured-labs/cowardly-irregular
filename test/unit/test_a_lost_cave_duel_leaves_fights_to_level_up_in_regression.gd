extends GutTest

## #1250: the Whispering Cave had no random fights until the Rogue's duel was won. A cave duel's gate stays
## open until the WIN, and OverworldController skips the encounter roll while any scene is pending, so a lost
## or skipped duel left the player walking an empty cave with no way to level up for a rematch.
## Now the unplayed duel is held until the next floor or cave entry, and a held duel is not pending.

const GameLoopScript := preload("res://src/GameLoop.gd")
const ControllerScript := preload("res://src/exploration/OverworldController.gd")

const ROGUE := "world1_spotlight_rogue_ch3"
const MAGE := "world1_spotlight_mage_ch3"
const FIGHTER := "world1_spotlight_fighter_ch2"
const ROGUE_WON := "cutscene_flag_spotlight_unlocked_rogue"
const MAGE_WON := "cutscene_flag_spotlight_unlocked_mage"

var _saved_constants: Dictionary = {}
var _saved_encounter: Dictionary = {}


## Never plays anything: the test says when a scene ends, and how.
class ScriptedDirector extends Node:
	signal cutscene_finished(cutscene_id: String)
	var played: Array = []
	var aborted: bool = false
	func can_play(_cutscene_id: String) -> bool:
		return true
	func play_cutscene(cutscene_id: String, _replay: bool = false) -> void:
		played.append(cutscene_id)
	func last_finished_was_aborted() -> bool:
		return aborted


## The real loop with its resume stubbed, so no map is built.
class QuietLoop extends "res://src/GameLoop.gd":
	var resumed: int = 0
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _input(_event: InputEvent) -> void:
		pass
	func _unhandled_input(_event: InputEvent) -> void:
		pass
	func _show_title_screen() -> void:
		pass
	func _resume_exploration_after_cutscene() -> void:
		resumed += 1
		_cutscene_cooldown = false
		current_state = LoopState.EXPLORATION


## Stands where the controller looks the loop up (/root/GameLoop) and answers with the real gate.
class LoopSeat extends Node:
	var loop: Node = null
	var party: Array = []  ## EncounterSystem's hero-mimic roll reads GameLoop.party
	func _get_pending_story_cutscene() -> String:
		return loop._get_pending_story_cutscene()


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_encounter = {
		"repel": EncounterSystem.repel_steps_remaining,
		"steps": EncounterSystem.steps_since_last_encounter,
		"enabled": EncounterSystem.encounters_enabled,
		"forced": EncounterSystem.forced_encounter_next_step,
		"mult": GameState.encounter_rate_multiplier,
	}
	GameState.game_constants.clear()
	for f in ["prologue", "chapter1", "chapter2", "chapter3"]:
		GameState.game_constants["cutscene_flag_%s_complete" % f] = true
	GameState.game_constants["cutscene_flag_spotlight_unlocked_cleric"] = true


func after_each() -> void:
	GameState.game_constants.clear()
	GameState.game_constants.merge(_saved_constants)
	EncounterSystem.repel_steps_remaining = _saved_encounter["repel"]
	EncounterSystem.steps_since_last_encounter = _saved_encounter["steps"]
	EncounterSystem.encounters_enabled = _saved_encounter["enabled"]
	EncounterSystem.forced_encounter_next_step = _saved_encounter["forced"]
	GameState.encounter_rate_multiplier = _saved_encounter["mult"]


func _cave_loop(floor_number: int, director: Node = null) -> Node:
	var gl: Node = autofree(QuietLoop.new())
	gl._current_map_id = "whispering_cave"
	gl._current_cave_floor = floor_number
	gl.current_state = gl.LoopState.EXPLORATION
	gl._cutscene_director = director if director != null else autofree(ScriptedDirector.new())
	return gl


## Plays whatever is pending and ends it the way a lost duel (aborted) or a held Esc (not aborted) does.
func _play_and_leave(gl: Node, lost: bool) -> void:
	var director: Node = gl._cutscene_director
	gl.check_pending_cutscene()
	director.aborted = lost
	director.cutscene_finished.emit(str(director.played.back()))


## Fights started over many forced rolls. Forced so a zero is the gate and never the dice.
func _fights_started(gl: Node, steps: int = 5) -> int:
	var seat := LoopSeat.new()
	seat.name = "GameLoop"
	seat.loop = gl
	assert_null(get_tree().root.get_node_or_null("GameLoop"), "FLOOR: nothing else sits at /root/GameLoop")
	get_tree().root.add_child(seat)
	var ctrl: Node = ControllerScript.new()
	ctrl.encounter_enabled = true
	add_child_autofree(ctrl)
	var fights := [0]
	ctrl.battle_triggered.connect(func(_e): fights[0] += 1)
	EncounterSystem.encounters_enabled = true
	EncounterSystem.repel_steps_remaining = 0
	GameState.encounter_rate_multiplier = 1.0
	for i in steps:
		EncounterSystem.forced_encounter_next_step = true
		ctrl._paused = false
		ctrl._on_player_moved(1)
	if ctrl._paused:
		ctrl.resume_exploration()
	get_tree().root.remove_child(seat)
	seat.free()
	return fights[0]


func test_control_a_duel_about_to_play_still_stops_the_roll() -> void:
	# struktured 2026-07-11: a roll must never race a scene on the same step. That rule stays.
	var gl := _cave_loop(1)
	assert_eq(gl._get_pending_story_cutscene(), ROGUE, "a first visit owes the Rogue's duel")
	assert_eq(_fights_started(gl), 0, "no fight may start while the duel is about to play")


func test_a_lost_duel_leaves_random_fights_on_that_floor() -> void:
	var gl := _cave_loop(1)
	_play_and_leave(gl, true)
	assert_eq(gl.resumed, 1, "FLOOR: the lost scene handed play back")
	assert_eq(gl._get_pending_story_cutscene(), "", "the lost duel waits, so it is not pending here")
	assert_gt(_fights_started(gl), 0, "the player can fight to level up after losing the duel")


func test_a_skipped_duel_leaves_random_fights_too() -> void:
	var gl := _cave_loop(1)
	_play_and_leave(gl, false)
	assert_false(bool(GameState.game_constants.get(ROGUE_WON, false)), "FLOOR: skipping the scene does not win the duel")
	assert_gt(_fights_started(gl), 0, "a skipped duel must not silence the floor")


func test_the_held_duel_does_not_come_back_after_every_fight() -> void:
	var gl := _cave_loop(1)
	_play_and_leave(gl, true)
	gl.check_pending_cutscene()
	assert_eq(gl._cutscene_director.played, [ROGUE], "a check on the same floor must not replay the lost duel")


func test_the_next_floor_offers_the_duel_again() -> void:
	var gl := _cave_loop(1)
	_play_and_leave(gl, true)
	gl._on_cave_floor_changed(2)
	assert_eq(gl._cutscene_director.played, [ROGUE, ROGUE], "a new floor offers the rematch")


func test_entering_the_cave_again_offers_the_duel_again() -> void:
	# The transition builds a map, which a detached loop cannot, so its line is read from source.
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var body := src.substr(src.find("func _on_area_transition("))
	body = body.substr(0, body.find("\nfunc "))
	var map_line := body.find("_set_current_map_id(target_map)")
	assert_gt(map_line, -1, "FLOOR: the transition still sets the map")
	assert_gt(body.find("_held_cave_duel = \"\""), map_line, "a change of map must release the held duel")


func test_the_mages_and_fighters_duels_wait_the_same_way() -> void:
	GameState.game_constants[ROGUE_WON] = true
	var mage := _cave_loop(3)
	assert_eq(mage._get_pending_story_cutscene(), MAGE, "FLOOR: floor 3 owes the Mage's duel")
	_play_and_leave(mage, true)
	assert_gt(_fights_started(mage), 0, "floor 3 has fights after the Mage's duel is lost")
	GameState.game_constants[MAGE_WON] = true
	var fighter := _cave_loop(5)
	assert_eq(fighter._get_pending_story_cutscene(), FIGHTER, "FLOOR: floor 5 owes the Fighter's duel")
	_play_and_leave(fighter, true)
	assert_gt(_fights_started(fighter), 0, "floor 5 has fights after the Fighter's duel is lost")


func test_the_next_duel_in_line_does_not_silence_the_floor_either() -> void:
	# Winning the Rogue's duel on floor 3 opens the Mage's gate, which never plays back to back.
	var gl := _cave_loop(3)
	gl.check_pending_cutscene()
	GameState.game_constants[ROGUE_WON] = true
	gl._cutscene_director.cutscene_finished.emit(ROGUE)
	assert_eq(gl._cutscene_director.played, [ROGUE], "FLOOR: the Mage's duel did not chain")
	assert_gt(_fights_started(gl), 0, "the floor has fights while the Mage's duel waits its turn")
	gl._on_cave_floor_changed(4)
	assert_eq(gl._cutscene_director.played, [ROGUE, MAGE], "and the Mage's duel comes on the next floor")


func test_only_a_cave_duel_is_ever_held() -> void:
	# Any other scene closes its own gate when it ends; holding one would lose a story beat.
	GameState.game_constants.erase("cutscene_flag_chapter3_complete")
	var gl := _cave_loop(1)
	gl._hold_unplayed_cave_duel()
	assert_eq(gl._get_pending_story_cutscene(), "world1_chapter3", "a story chapter stays pending")
	assert_eq(_fights_started(gl), 0, "and still stops the roll")


func test_quitting_to_title_ends_the_visit_even_if_continue_opens_the_same_cave() -> void:
	var gl := _cave_loop(1)
	_play_and_leave(gl, true)
	assert_eq(gl._get_pending_story_cutscene(), "", "the loss leaves room for random fights")
	gl._on_quit_to_title()
	assert_eq(gl._get_pending_story_cutscene(), ROGUE, "the next session has its own duel")
