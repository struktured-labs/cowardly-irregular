extends GutTest

## Chapter 7 told of a drop from a rooftop, a chase and a corner over one still painting with nobody in it (2026-12-25).

const T := "masterite_tempo_medieval"

var _d: Node


## Counts what is handed on after a run. Untyped on purpose: the real one refuses a freed argument at the call, which only the log shows.
class DustCounter extends "res://src/cutscene/CutsceneDirector.gd":
	var handed_on := 0
	func _let_dust_settle(dust) -> void:
		handed_on += 1
		if is_instance_valid(dust):
			super(dust)


func before_each() -> void:
	_d = DustCounter.new()
	add_child_autofree(_d)


func _at() -> Vector2:
	var spr = _d._props.get(T, null)
	return spr.position / _d.get_viewport().get_visible_rect().size if spr != null else Vector2(-9, -9)


## Every step up to the narration that holds `words`, played as a skip plays them: at once, each in its end state.
func _play_until(words: String) -> void:
	_d._skipping = true
	for step in JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_chapter7.json"))["steps"]:
		if str(step).contains(words):
			_d._skipping = false
			return
		if step["type"] in ["show_figure", "move_figure", "hide_prop"]:
			_d._execute_step(step)
	_d._skipping = false
	fail_test("nobody says '%s' in chapter 7" % words)


func test_nobody_is_there_before_the_drop() -> void:
	_play_until("closed his notebook")
	assert_false(_d._props.has(T))


func test_it_has_landed_on_screen_when_the_words_say_so() -> void:
	_play_until("dropped from a rooftop")
	assert_true(_d._props.has(T), "the Tempo is there")
	assert_between(_at().x, 0.5, 0.9, "on the right: it is drawn looking left, at the party")
	assert_between(_at().y, 0.6, 0.85, "on the ground, not in the air")


func test_it_is_gone_during_the_chase_and_cornered_after() -> void:
	_play_until("The chase through")
	assert_false(_d._props.has(T), "it ran")
	_play_until("cornered against a wall")
	assert_true(_d._props.has(T), "and here it is")
	assert_between(_at().x, 0.5, 0.9, "on the right again")


func test_a_figure_goes_all_the_way_and_a_held_button_hurries_it() -> void:
	_d._step_show_figure({"monster": T, "at": [0.68, 0.76], "scale": 2})
	Input.action_press("ui_accept")
	await _d._step_move_figure({"monster": T, "to": [-0.25, 0.76], "duration": 0.6})
	Input.action_release("ui_accept")
	assert_almost_eq(_at().x, -0.25, 0.01, "off the screen, not stopped at its edge")
	var spr: AnimatedSprite2D = _d._props[T]
	assert_lt(spr.position.x + 128.0 * spr.scale.x, 0.0, "no sword left at the edge")


func test_a_runner_hops_and_kicks_up_dust_then_stands_level() -> void:
	_d._step_show_figure({"monster": T, "at": [0.68, 0.76], "scale": 2})
	var spr: AnimatedSprite2D = _d._props[T]
	var ground: float = spr.offset.y
	var tops := [0, 0.0, 0.0]
	var watch := func():
		tops[0] = maxi(tops[0], 1 if _d._props.has("dust") else 0)
		tops[1] = maxf(tops[1], ground - spr.offset.y)
		if _d._props.has("dust"):
			tops[2] = spr.position.y - _d._props["dust"].position.y
	get_tree().process_frame.connect(watch)
	await _d._step_move_figure({"monster": T, "to": [0.3, 0.76], "duration": 0.4, "strides": 3})
	get_tree().process_frame.disconnect(watch)
	assert_eq(tops[0], 1, "dust")
	assert_between(tops[2], 40.0, 60.0, "at the feet: the sheet leaves 26 rows under them, drawn at twice their size")
	assert_gt(tops[1], 3.0, "it leaves the ground")
	assert_almost_eq(spr.offset.y, ground, 0.01, "and stands level when it stops")
	assert_eq(_d.handed_on, 1, "CONTROL: a run that ends hands its dust on, to settle")


func test_a_scene_cut_off_in_the_middle_of_a_run_lets_go() -> void:
	_d._step_show_figure({"monster": T, "at": [0.68, 0.76], "scale": 2})
	var done := [false]
	var run := func():
		await _d._step_move_figure({"monster": T, "to": [-0.25, 0.76], "duration": 30.0, "strides": 3})
		done[0] = true
	run.call()
	await get_tree().process_frame
	assert_true(_d._props.has("dust"), "CONTROL: it is running")
	assert_false(done[0], "CONTROL: and not there yet")
	_d._clear_background()
	for _i in 5:
		await get_tree().process_frame
	assert_true(done[0], "the step ends with the figure, not 30 seconds later")
	assert_eq(_d.handed_on, 0, "dust that is gone is handed to nobody")


func test_a_fall_has_no_hops() -> void:
	for step in JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_chapter7.json"))["steps"]:
		if step["type"] == "move_figure":
			assert_eq(step.has("strides"), float(step["to"][0]) < 0.0, "only the run off the screen is on foot")


func test_moving_somebody_who_is_not_there_does_nothing() -> void:
	await _d._step_move_figure({"monster": T, "to": [0.5, 0.5], "duration": 0.1})
	assert_false(_d._props.has(T))
