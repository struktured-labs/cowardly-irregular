extends GutTest

## A map's own save is refused while its arrival scene plays, so a new game's first save waited for the five-minute timer after Harmonia's conscription; the save now follows the scene (cowir-main 40475, 2026-12-29).


func _finish_handler() -> String:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var at := src.find("func _play_story_cutscene(cutscene_id: String) -> bool:")
	var end := src.find("CONNECT_ONE_SHOT)", at)
	return src.substr(at, end - at) if at >= 0 and end > at else ""


func test_a_finished_scene_saves_once_the_party_walks() -> void:
	var body := _finish_handler()
	assert_ne(body, "", "the finish handler is found")
	var resume := body.rfind("_resume_exploration_after_cutscene()")
	var save := body.find("_save_once_the_scene_is_over()")
	assert_gt(save, resume, "the save comes after the last resume, on the path a finished scene takes")


func test_an_aborted_scene_and_the_demo_card_do_not_save() -> void:
	var body := _finish_handler()
	var save := body.find("_save_once_the_scene_is_over()")
	for marker in ["last_finished_was_aborted()", "_return_to_title_after_demo_end()"]:
		var at := body.find(marker)
		assert_gt(at, -1, marker)
		var ret := body.find("return", at)
		assert_true(ret > at and ret < save, "%s returns before the save" % marker)


func test_the_save_waits_for_walking_and_is_bounded() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var at := src.find("func _save_once_the_scene_is_over() -> void:")
	assert_gt(at, -1, "the helper exists")
	var body := src.substr(at, src.find("\nfunc ", at + 1) - at)
	assert_string_contains(body, "for i in SCENE_END_SAVE_FRAMES", "the wait is bounded")
	assert_string_contains(body, "current_state == LoopState.EXPLORATION and SaveSystem", "it saves only once the party walks")
	assert_string_contains(body, "SaveSystem.auto_save()", "through the auto-save, so every refusal still applies")
