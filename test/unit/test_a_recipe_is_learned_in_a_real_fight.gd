extends GutTest

## struktured 2026-11-29: "recipe learned card: make it happen". The catalog, ledger, matcher and reveal existed unwired;
## these arms pin the wire: a hand-picked battle command counts through RecipeMatcher into GameState's ledger when the
## round locks in, autobattle/grind/Repeat never count, the tenth use earns the card once and queues its reveal, the
## reveal runs after the victory screen, and the ledger rides the save and dies with New Game.

const BM_PATH := "res://src/battle/BattleManager.gd"
const GL_PATH := "res://src/GameLoop.gd"
const GS_PATH := "res://src/meta/GameState.gd"
const FINISH := "finish_under_25"

var _hero: Combatant
var _foe: Combatant
var _saved_party: Array[Combatant] = []
var _saved_pending: Array = []
var _saved_prev: Dictionary = {}
var _saved_global_auto := false
var _saved_auto: Dictionary = {}
var _saved_grinding := false
var _saved_ledger: Dictionary = {}
var _saved_reveals: Array = []


func before_each() -> void:
	RecipeCatalog._reset_cache_for_test()
	_hero = _make("Recipe Tester", 100)
	_foe = _make("Foe", 100)
	_saved_party = BattleManager.player_party.duplicate()
	_saved_pending = BattleManager.pending_actions.duplicate()
	_saved_prev = BattleManager.previous_round_actions.duplicate(true)
	_saved_global_auto = BattleManager.is_autobattle_enabled
	_saved_auto = AutobattleSystem.autobattle_enabled.duplicate()
	_saved_grinding = AutogrindSystem.is_grinding
	_saved_ledger = GameState.recipe_ledger.to_dict()
	_saved_reveals = GameState.take_recipe_reveals()
	GameState.recipe_ledger.reset()
	BattleManager.player_party.assign([_hero])
	BattleManager.pending_actions.clear()
	BattleManager.is_autobattle_enabled = false
	AutobattleSystem.autobattle_enabled.erase(_id())
	AutogrindSystem.is_grinding = false


func after_each() -> void:
	BattleManager.player_party.assign(_saved_party)
	BattleManager.pending_actions.assign(_saved_pending)
	BattleManager.previous_round_actions = _saved_prev
	BattleManager.is_autobattle_enabled = _saved_global_auto
	AutobattleSystem.autobattle_enabled = _saved_auto
	AutogrindSystem.is_grinding = _saved_grinding
	GameState.take_recipe_reveals()
	GameState.recipe_ledger.from_dict(_saved_ledger)
	for e in _saved_reveals:
		GameState._pending_recipe_reveals.append(e)


func _make(n: String, hp: int) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = n
	c.max_hp = 100
	c.current_hp = hp
	c.is_alive = true
	autofree(c)
	return c


func _id() -> String:
	return BattleManager._get_character_id(_hero)


## The attack player_attack queues, stamped the way player_attack stamps it, then the round locks in.
func _choose_attack_and_lock() -> Dictionary:
	var action := {"type": "attack", "combatant": _hero, "target": _foe, "speed": 1.0}
	BattleManager._stamp_recipe_choice(action, _hero, [action])
	BattleManager.pending_actions.append(action)
	BattleManager._commit_recipe_choices()
	BattleManager.pending_actions.erase(action)
	return action


func test_a_hand_picked_finish_counts_when_the_round_locks_in() -> void:
	_foe.current_hp = 20
	assert_true(FINISH in BattleManager.recipe_choice_ids(_hero, [{"type": "attack", "target": _foe}]),
		"CONTROL: the matcher says an Attack on a 20%% foe counts toward '%s'" % FINISH)
	var action := {"type": "attack", "combatant": _hero, "target": _foe, "speed": 1.0}
	BattleManager._stamp_recipe_choice(action, _hero, [action])
	assert_true(action.has(BattleManager.RECIPE_CHOICE_KEY), "a manual command carries its recipe choice")
	assert_eq(GameState.recipe_ledger.count(_id(), FINISH), 0, "nothing counts at the press: Go Back can still take it back")
	BattleManager.pending_actions.append(action)
	BattleManager._commit_recipe_choices()
	assert_eq(GameState.recipe_ledger.count(_id(), FINISH), 1, "the locked-in round counted the hand-picked finish once")
	assert_false(action.has(BattleManager.RECIPE_CHOICE_KEY), "the stamp is spent, so it cannot count twice")
	BattleManager._commit_recipe_choices()
	assert_eq(GameState.recipe_ledger.count(_id(), FINISH), 1, "a second lock-in of the same queue counted again")


func test_the_choice_is_read_at_the_press_not_from_the_outcome() -> void:
	_foe.current_hp = 20
	var action := {"type": "attack", "combatant": _hero, "target": _foe, "speed": 1.0}
	BattleManager._stamp_recipe_choice(action, _hero, [action])
	_foe.current_hp = 90  # an ally healed it before the round locked: the player still chose the finish
	BattleManager.pending_actions.append(action)
	BattleManager._commit_recipe_choices()
	assert_eq(GameState.recipe_ledger.count(_id(), FINISH), 1, "the count follows the state the player saw when choosing")


func test_a_healthy_target_teaches_nothing() -> void:
	_foe.current_hp = 90
	_choose_attack_and_lock()
	assert_eq(GameState.recipe_ledger.count(_id(), FINISH), 0, "an Attack on a 90% foe counted as a finish")


func test_an_autobattle_turn_counts_nothing() -> void:
	_foe.current_hp = 20
	AutobattleSystem.autobattle_enabled[_id()] = true
	var a := _choose_attack_and_lock()
	assert_false(a.has(BattleManager.RECIPE_CHOICE_KEY), "a character on autobattle got a recipe stamp")
	assert_eq(GameState.recipe_ledger.count(_id(), FINISH), 0, "an autobattle turn counted — the script would teach itself")
	AutobattleSystem.autobattle_enabled.erase(_id())
	BattleManager.is_autobattle_enabled = true
	_choose_attack_and_lock()
	assert_eq(GameState.recipe_ledger.count(_id(), FINISH), 0, "the global autobattle flag counted")


func test_a_grind_counts_nothing() -> void:
	_foe.current_hp = 20
	AutogrindSystem.is_grinding = true
	_choose_attack_and_lock()
	assert_eq(GameState.recipe_ledger.count(_id(), FINISH), 0, "an autogrind turn counted")


func test_an_unstamped_action_counts_nothing() -> void:
	## The AI selection path and Repeat queue actions with no stamp; the lock-in must not invent one.
	_foe.current_hp = 20
	BattleManager.pending_actions.append({"type": "attack", "combatant": _hero, "target": _foe, "speed": 1.0})
	BattleManager._commit_recipe_choices()
	assert_eq(GameState.recipe_ledger.count(_id(), FINISH), 0, "an action nobody stamped counted")


func test_repeat_never_replays_a_stamp() -> void:
	_foe.current_hp = 20
	var action := {"type": "attack", "combatant": _hero, "target": _foe, "speed": 1.0}
	BattleManager._stamp_recipe_choice(action, _hero, [action])
	BattleManager.pending_actions.append(action)
	BattleManager._commit_recipe_choices()
	BattleManager._save_previous_actions()
	var saved: Array = BattleManager.previous_round_actions.get(_hero.combatant_name.to_lower(), [])
	assert_eq(saved.size(), 1, "CONTROL: the round was saved for Repeat")
	for s in saved:
		assert_false((s as Dictionary).has(BattleManager.RECIPE_CHOICE_KEY), "Repeat's copy carries a recipe stamp")


func test_the_tenth_hand_picked_finish_earns_the_card_once_and_queues_its_reveal() -> void:
	_foe.current_hp = 20
	var need := RecipeCatalog.threshold(FINISH)
	assert_gt(need, 1, "CONTROL: the finish needs more than one use")
	watch_signals(GameState.recipe_ledger)
	for i in need - 1:
		_choose_attack_and_lock()
	assert_false(GameState.recipe_ledger.is_earned(_id(), FINISH), "earned before the %d-th use" % need)
	assert_eq(GameState.pending_recipe_reveal_count(), 0, "a reveal was queued before the card was earned")
	_choose_attack_and_lock()
	assert_true(GameState.recipe_ledger.is_earned(_id(), FINISH), "the %d-th hand-picked finish did not earn it" % need)
	assert_signal_emit_count(GameState.recipe_ledger, "recipe_earned", 1)
	for i in 3:
		_choose_attack_and_lock()
	assert_signal_emit_count(GameState.recipe_ledger, "recipe_earned", 1)
	var q := GameState.take_recipe_reveals()
	assert_eq(q, [{"actor_id": _id(), "recipe_id": FINISH}], "exactly one reveal queued for the card")
	assert_eq(GameState.pending_recipe_reveal_count(), 0, "taking the reveals empties the queue")
	var d := GameState.recipe_ledger.reveal_dict(_id(), FINISH)
	assert_eq(int(d["progress"]), need, "the reveal shows a full card")


func test_every_player_command_stamps_and_ai_and_repeat_do_not() -> void:
	var src := FileAccess.get_file_as_string(BM_PATH)
	for fn in ["player_attack", "player_use_ability", "player_defer", "player_advance", "player_item"]:
		assert_true(_body(src, fn).contains("_stamp_recipe_choice("), "%s does not stamp its recipe choice" % fn)
	for fn in ["_process_ai_selection", "_queue_repeated_action", "repeat_previous_actions", "player_group_attack"]:
		assert_false(_body(src, fn).contains("_stamp_recipe_choice("), "%s stamps a recipe choice it did not make by hand" % fn)
	var exec := _body(src, "_start_execution_phase")
	assert_true(exec.find("_commit_recipe_choices()") >= 0 and exec.find("_commit_recipe_choices()") < exec.find("_save_previous_actions()"),
		"the lock-in must count BEFORE Repeat saves the round, or Repeat keeps the stamp")


func test_the_reveal_runs_after_the_victory_screen_and_before_the_exit() -> void:
	var src := FileAccess.get_file_as_string(GL_PATH)
	var body := _body(src, "_on_battle_ended")
	var confirm := body.find("await _wait_for_confirm_victory()\n\t\t## \"Recipe Learned!\"")
	var reveal := body.find("await _reveal_learned_recipes()")
	var chain := body.find("await _continue_chain()")
	var exit_t := body.find("BattleTransition.play_exit_transition(true)")
	assert_gt(confirm, -1, "the won battle's confirm is not followed by the recipe reveal")
	assert_true(reveal > confirm and reveal < chain and reveal < exit_t,
		"order must be victory confirm → reveal → chain/exit (confirm %d reveal %d chain %d exit %d)" % [confirm, reveal, chain, exit_t])
	var fn := _body(src, "_reveal_learned_recipes")
	assert_true(fn.contains("VictoryResults"), "the reveal must wait for a victory screen to have been up")
	assert_true(fn.contains("RecipeReveal.show_recipe(") and fn.contains("reveal_dict("), "the reveal shows the ledger's own dict")


func test_the_reveal_the_loop_waits_on_leaves_the_tree_when_dismissed() -> void:
	_foe.current_hp = 20
	for i in RecipeCatalog.threshold(FINISH):
		_choose_attack_and_lock()
	var e: Dictionary = GameState.take_recipe_reveals()[0]
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var r := RecipeReveal.show_recipe(vp, GameState.recipe_ledger.reveal_dict(str(e["actor_id"]), str(e["recipe_id"])))
	await wait_seconds(RecipeReveal.PIP_LEAD + RecipeReveal.PIP_STEP * 10 + 0.6)
	assert_true(r.is_dismissable(), "the reveal never became dismissable")
	assert_eq(r.text_label("title").text, "Recipe Learned!", "the reveal's title")
	r.dismiss()
	await wait_seconds(0.5)
	assert_false(is_instance_valid(r) and not r.is_queued_for_deletion(), "a dismissed reveal stays up, so GameLoop would wait on it")


func test_progress_rides_the_save_and_dies_with_new_game() -> void:
	_foe.current_hp = 20
	_choose_attack_and_lock()
	var save: Dictionary = GameState._create_save_data()
	assert_true(save.has("autobattle_recipes"), "the save does not carry the ledger")
	var back := RecipeLedger.new()
	back.from_dict(JSON.parse_string(JSON.stringify(save["autobattle_recipes"])))
	assert_eq(back.count(_id(), FINISH), 1, "the count did not survive a JSON round trip")
	var src := FileAccess.get_file_as_string(GS_PATH)
	var apply := _body(src, "_apply_save_data")
	assert_true(apply.contains("recipe_ledger.from_dict(") and apply.contains("recipe_ledger.reset()"),
		"load must restore the ledger, and a save without it (.858 and older) must load with none")
	assert_true(_body(src, "reset_game_state").contains("recipe_ledger.reset()"), "New Game keeps last run's cards")


## A top-level function's text, up to the next top-level func.
func _body(src: String, fn: String) -> String:
	var start := src.find("\nfunc %s(" % fn)
	if start < 0:
		return ""
	var nxt := src.find("\nfunc ", start + 6)
	return src.substr(start, (nxt if nxt > 0 else src.length()) - start)
