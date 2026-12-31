extends GutTest

## Madame Orrery's scene put a Fool Card and a luck charm in the bag and no line on screen named them as received (2026-12-28).

const STUB := "res://test/unit/_test_game_loop_stub.gd"

var _d: Node
var _loop: Node
var _mine: bool = false
var _hero: Combatant


func before_each() -> void:
	_loop = get_tree().root.get_node_or_null("GameLoop")
	_mine = _loop == null
	if _mine:
		_loop = load(STUB).new()
		_loop.name = "GameLoop"
		get_tree().root.add_child(_loop)
	_hero = Combatant.new()
	_loop.party.push_front(_hero)
	_d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(_d)


func after_each() -> void:
	_loop.party.erase(_hero)
	_hero.free()
	if _mine:
		_loop.free()
	for layer in Toast._active_layers:
		if is_instance_valid(layer):
			layer.queue_free()


func _toasted() -> String:
	var out := ""
	for layer in Toast._active_layers:
		if is_instance_valid(layer):
			if layer.is_queued_for_deletion():
				continue
			for l in layer.find_children("*", "Label", true, false):
				out += l.text + "\n"
	return out


func test_it_is_said_once_after_the_scene() -> void:
	_d._active = true
	_d._step_give_item({"item": "fool_card"})
	_d._step_give_item({"item": "luck_charm_minor"})
	_d._say_what_was_given()
	assert_eq(_toasted(), "", "not while the scene, or one chained to it, is on")
	_d._active = false
	_d._say_what_was_given()
	assert_string_contains(_toasted(), "Received: Fool Card, Minor Luck Charm")
	assert_eq(_d._handed_over.size(), 0, "and only once")


func test_a_replay_gives_nothing_and_says_nothing() -> void:
	_d._replay = true
	_d._step_give_item({"item": "fool_card"})
	_d._replay = false
	_d._say_what_was_given()
	assert_eq(_toasted(), "")


## Skipping Bram's scene put his shield in the bag without a word: the reveal went with the skip.
func test_a_skipped_reveal_is_named_too() -> void:
	_d._commit_skipped_grant({"item": "untested_shield", "name": "The Untested Shield"})
	_d._say_what_was_given()
	assert_string_contains(_toasted(), "Received: The Untested Shield")


func test_skipping_a_reveal_names_the_item_as_it_appears_in_the_bag() -> void:
	var step := {"item": "arbiter_grade_fragment", "name": "Arbiter's Final Paper", "quantity": 2}
	_d._commit_skipped_grant(step)
	_d._say_what_was_given()
	assert_string_contains(_toasted(), "Received: Grade Fragment x2")


func test_a_grant_reached_during_skip_uses_the_bag_name_too() -> void:
	_d._skipping = true
	await _d._step_grant_item({"item": "arbiter_grade_fragment", "name": "Arbiter's Final Paper"})
	_d._say_what_was_given()
	assert_string_contains(_toasted(), "Received: Grade Fragment")


func test_a_scene_never_played_at_all_says_it_as_well() -> void:
	_d.commit_unplayed_side_effects("world1_bram_shield")
	assert_string_contains(_toasted(), "Received: The Untested Shield")


func test_the_end_of_a_scene_asks_for_it() -> void:
	var src := FileAccess.get_file_as_string("res://src/cutscene/CutsceneDirector.gd")
	assert_gt(src.find("timeout.connect(_say_what_was_given)"), src.find("cutscene_finished.emit(finished_id)"), "after everyone heard that it ended")
