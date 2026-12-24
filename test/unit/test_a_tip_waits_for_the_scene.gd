extends GutTest

## Arriving in World 2, the "New World" tip opened over the demo's last scene and took the first button press (seen in the photographs, 2026-12-24).


class Stage extends Node:
	var on := true
	func holds_tips() -> bool:
		return on


var _shown: Dictionary
var _consts: Dictionary
var _map: Node


func before_each() -> void:
	_shown = TutorialHint._shown_hints.duplicate()
	_consts = GameState.game_constants.duplicate(true)
	TutorialHint._shown_hints.clear()
	for id in ["movement", "world_transition"]:
		GameState.game_constants.erase("tutorial_" + id)
	TutorialHints._pending.clear()
	TutorialHints._stage_holder = null
	_map = Node.new()
	add_child_autofree(_map)


func after_each() -> void:
	TutorialHints._pending.clear()
	TutorialHints._stage_holder = null
	TutorialHints._on_screen = {}
	TutorialHint._shown_hints = _shown
	GameState.game_constants = _consts


func _tips() -> Array:
	return _map.get_children().filter(func(n): return n is TutorialHint and n._active)


func test_a_tip_asked_for_during_a_scene_comes_after_it() -> void:
	var scene := Stage.new()
	add_child_autofree(scene)
	TutorialHints.hold_for(scene)
	TutorialHints.show(_map, "world_transition")
	assert_eq(_tips().size(), 0, "the scene has the stage")
	scene.on = false
	TutorialHints.give_back()
	assert_eq(_tips().size(), 1, "and the tip is not lost")


func test_an_open_tip_steps_aside_and_comes_back() -> void:
	TutorialHints.show(_map, "world_transition")
	assert_eq(_tips().size(), 1, "CONTROL: it is up before the scene")
	var scene := Stage.new()
	add_child_autofree(scene)
	TutorialHints.hold_for(scene)
	assert_eq(_tips().size(), 0, "it steps aside")
	assert_false(TutorialHint.is_any_active(), "and takes no button press")
	scene.on = false
	TutorialHints.give_back()
	assert_eq(_tips().size(), 1, "its one showing was not spent")


func test_a_scene_that_was_freed_holds_nothing() -> void:
	var scene := Stage.new()
	TutorialHints.hold_for(scene)
	scene.free()
	TutorialHints.show(_map, "movement")
	assert_eq(_tips().size(), 1)


func test_the_director_holds_them_but_not_during_its_duel() -> void:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	assert_false(d.holds_tips(), "CONTROL: nothing plays")
	d._active = true
	assert_true(d.holds_tips())
	d._battle_in_flight = true
	assert_false(d.holds_tips(), "a duel is a real fight, with its own tips")
	d._battle_in_flight = false
	d._active = false


func test_a_real_scene_takes_the_stage_and_gives_it_back() -> void:
	TutorialHints.show(_map, "world_transition")
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	var during := []
	d.cutscene_started.connect(func(_id): during.append(_tips().size()))
	await d.play_cutscene_from_data("tip_test", {"background": "harmonia_inn", "keep_music": true, "steps": [{"type": "wait", "duration": 0.05}]})
	assert_eq(during, [0], "nothing over the scene")
	var waited := 0.0
	while _tips().is_empty() and waited < 5.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	assert_eq(_tips().size(), 1, "and it is back once the scene is over")


func _opening_of(id: String) -> Dictionary:
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))
	var kept: Array = []
	for step in scene["steps"]:
		if step.get("type") != "set_flag":
			kept.append(step)
		if step.get("type") in ["narration", "dialogue"]:
			break
	scene["steps"] = kept
	return scene


## Driven (cowir-main 39047): the real World 2 map on a fresh save asks for its tip, the arrival and the end card play, a button is pressed all the way.
func test_arriving_in_world_two_on_a_fresh_save() -> void:
	var world: int = GameState.current_world
	var was: Node = MapSystem.current_map
	GameState.current_world = 2
	var map: Node = load("res://src/exploration/SuburbanOverworld.gd").new()
	add_child_autofree(map)
	MapSystem.current_map = map
	await get_tree().process_frame
	assert_true(TutorialHint.is_any_active(), "CONTROL: the map does ask for its tip")
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	var played: Array = []
	d.cutscene_finished.connect(func(id: String) -> void:
		played.append(id)
		if id == "arrival":
			d.play_cutscene_from_data("end_card", _opening_of("demo_end")))
	d.play_cutscene_from_data("arrival", _opening_of("world2_prologue"))
	var over_a_scene := 0
	var spent := 0.0
	var frame := 0
	while played.size() < 2 and spent < 40.0:
		if d.is_active() and TutorialHint.is_any_active():
			over_a_scene += 1
		if frame % 6 < 2:
			var press := InputEventAction.new()
			press.action = "ui_accept"
			press.pressed = frame % 6 == 0
			Input.parse_input_event(press)
		frame += 1
		await get_tree().process_frame
		spent += get_process_delta_time()
	Input.action_release("ui_accept")
	assert_eq(played, ["arrival", "end_card"], "both scenes played to their end")
	assert_eq(over_a_scene, 0, "no tip over either, not for a frame")
	spent = 0.0
	while not TutorialHint.is_any_active() and spent < 5.0:
		await get_tree().process_frame
		spent += get_process_delta_time()
	assert_true(TutorialHint.is_any_active(), "and with the stage free again, the tip is there")
	MapSystem.current_map = was if is_instance_valid(was) else null
	GameState.current_world = world
