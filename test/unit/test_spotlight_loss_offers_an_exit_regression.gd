extends GutTest

## struktured 2026-12-02: after a spotlight loss the player must get a real choice —
## retry the duel OR return to last save — and must never be forced to keep doing the fight.


func test_spotlight_loss_screen_names_return_to_last_save() -> void:
	var screen := GameOverScreen.new()
	add_child_autofree(screen)
	screen.second_row_when_save = "Return to last save"
	screen._has_save = true
	assert_eq(screen.second_option_label(), "Return to last save")
	screen._has_save = false
	assert_eq(screen.second_option_label(), "Title", "with no save, Title is still the way out (#406)")


func test_retry_is_the_default_selection_on_the_loss_screen() -> void:
	# struktured: Retry stays the default. The second row is the way out, not the first pick.
	var screen := GameOverScreen.new()
	add_child_autofree(screen)
	screen.second_row_when_save = "Return to last save"
	screen.show_game_over(true)
	assert_eq(screen._selected_index, 0, "Retry is selected when the loss screen opens")
	assert_eq(screen.second_option_label(), "Return to last save")


func test_regular_game_over_still_says_continue() -> void:
	var screen := GameOverScreen.new()
	add_child_autofree(screen)
	screen._has_save = true
	assert_eq(screen.second_option_label(), "Continue", "regular game over wording is unchanged")


func _director() -> Node:
	var d: Node = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	return d


class ChoiceStub extends Node:
	var results: Array = []
	var calls: int = 0
	var choices: Array = []
	var choice_calls: int = 0
	var exits: Array = []

	func start_solo_battle(_job: String, _enemy: String, _opts: Dictionary = {}) -> String:
		calls += 1
		await get_tree().process_frame
		if results.is_empty():
			return "defeat"
		return str(results.pop_front())

	func offer_spotlight_loss_choice() -> String:
		choice_calls += 1
		await get_tree().process_frame
		if choices.is_empty():
			return "continue"
		return str(choices.pop_front())

	func take_spotlight_loss_exit(choice: String) -> void:
		exits.append(choice)


class NoChoiceStub extends Node:
	var calls: int = 0

	func start_solo_battle(_job: String, _enemy: String, _opts: Dictionary = {}) -> String:
		calls += 1
		await get_tree().process_frame
		return "defeat"


var _stub: Node


func before_each() -> void:
	_stub = null


func after_each() -> void:
	if _stub != null and is_instance_valid(_stub):
		if _stub.get_parent() != null:
			_stub.get_parent().remove_child(_stub)
		_stub.free()
	_stub = null


func _install(stub: Node) -> Node:
	stub.name = "GameLoop"
	get_tree().root.add_child(stub)
	_stub = stub
	return stub


func test_returning_to_last_save_leaves_the_duel_after_one_loss() -> void:
	var stub: ChoiceStub = _install(ChoiceStub.new()) as ChoiceStub
	stub.results = ["defeat"]
	stub.choices = ["continue"]
	var d: Node = _director()
	d._active = true
	await d._step_battle({
		"type": "battle",
		"combatants": ["fighter"],
		"enemies": ["fighter_skeleton_knight"],
		"on_defeat": "retry",
	})
	assert_eq(stub.calls, 1, "Return to last save must not launch another attempt")
	assert_eq(stub.choice_calls, 1, "the loss screen was offered")
	assert_eq(stub.exits, ["continue"], "the leave is handed to GameLoop to load the save after the cutscene tears down")
	assert_true(d._aborted, "the cutscene must abort so the completion flag is not set")


func test_retry_is_the_players_choice_not_the_default() -> void:
	var stub: ChoiceStub = _install(ChoiceStub.new()) as ChoiceStub
	stub.results = ["defeat", "victory"]
	stub.choices = ["retry"]
	await _director()._step_battle({
		"type": "battle",
		"combatants": ["fighter"],
		"enemies": ["fighter_skeleton_knight"],
		"on_defeat": "retry",
	})
	assert_eq(stub.calls, 2, "Retry launches one more attempt, then a win ends the loop")
	assert_eq(stub.choice_calls, 1)
	assert_eq(stub.exits, [])


func test_a_missing_choice_method_does_not_retry_forever() -> void:
	# The pre-fix soft lock: on_defeat retry looped with no way out. If the host cannot offer
	# a screen, leave the duel rather than defaulting to another attempt.
	var stub: NoChoiceStub = _install(NoChoiceStub.new()) as NoChoiceStub
	var d: Node = _director()
	d._active = true
	await d._step_battle({
		"type": "battle",
		"combatants": ["fighter"],
		"enemies": ["fighter_skeleton_knight"],
		"on_defeat": "retry",
	})
	assert_eq(stub.calls, 1, "with no choice screen, the duel must stop after the loss")
	assert_true(d._aborted)


func test_retry_branch_never_continues_without_an_explicit_retry() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/cutscene/CutsceneDirector.gd")
	var i: int = src.find("func _step_battle")
	assert_gt(i, -1)
	var body: String = src.substr(i, src.find("\nfunc ", i + 1) - i)
	var retry_i: int = body.find("\"retry\":")
	var fail_i: int = body.find("fail_forward")
	assert_gt(retry_i, -1)
	var retry_block: String = body.substr(retry_i, fail_i - retry_i)
	assert_true(retry_block.contains("offer_spotlight_loss_choice"),
		"the retry branch must ask the player")
	assert_true(retry_block.contains("if choice != \"retry\""),
		"any answer other than Retry must leave")
	# A bare continue after the sting is fine, but only after that guard.
	var sting: int = retry_block.find("await _play_spotlight_retry_sting()")
	var leave: int = retry_block.find("if choice != \"retry\"")
	var relaunch: int = retry_block.rfind("continue")
	assert_true(leave >= 0 and sting > leave and relaunch > sting,
		"relaunch (sting + continue) must sit behind the Retry guard, never before it")


func test_gameloop_wires_the_choice_to_a_save_or_the_title() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/GameLoop.gd")
	assert_true(src.contains("func offer_spotlight_loss_choice"), "GameLoop must present the screen")
	assert_true(src.contains("Return to last save"), "the second row uses struktured's words")
	assert_true(src.contains("func take_spotlight_loss_exit"), "the leave is stashed until the director is down")
	assert_true(src.contains("func _take_pending_spotlight_loss_exit"), "and taken instead of a normal exploration resume")
	assert_true(src.contains("func _continue_from_most_recent_save"), "Return to last save uses the same load as game-over Continue")
	var resume: int = src.find("func _resume_exploration_after_cutscene")
	var head: String = src.substr(resume, 400)
	assert_true(head.contains("_take_pending_spotlight_loss_exit"),
		"the cutscene-finished resume must honor a pending Return to last save before walking back into the map")
