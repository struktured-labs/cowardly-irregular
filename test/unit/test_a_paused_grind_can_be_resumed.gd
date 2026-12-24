extends GutTest

## Pausing a grind hands back the field, and the badge says "Press P to resume". The only code that read P was the running
## grind's own branch, which a field never enters: P did nothing, a pad's Select turned autobattle on instead, and with the
## session still open no new grind could start either.

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const ControllerScript := preload("res://src/autogrind/AutogrindController.gd")

var _ag: Dictionary
var _gl: Node
var _c: Node


class StubField extends Node:
	var paused := false
	func pause() -> void:
		paused = true


func before_each() -> void:
	_ag = AutogrindState.snapshot_and_isolate()
	_gl = load("res://src/GameLoop.gd").new()
	add_child_autofree(_gl)
	_c = ControllerScript.new()
	_c.headless_mode = true  # no Engine.time_scale change on resume
	_gl.add_child(_c)
	_c.set_process(false)  # no next battle is asked for
	_gl._autogrind_controller = _c
	var field := StubField.new()
	add_child_autofree(field)
	_gl._exploration_scene = field
	_gl._is_autogrinding = true
	_gl.current_state = _gl.LoopState.EXPLORATION
	_c._state = _c.State.BETWEEN_BATTLES
	_c.pause_grind()
	assert_true(_c.is_paused(), "CONTROL: the grind is paused and the field is back")


func after_each() -> void:
	AutogrindState.restore(_ag)
	Engine.time_scale = 1.0
	SoundManager.stop_music()


func _p() -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = KEY_P
	e.pressed = true
	return e


func _select() -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_BACK
	e.pressed = true
	return e


func test_p_and_select_both_resume_it() -> void:
	for press in [_p(), _select()]:
		_c._state = _c.State.PAUSED
		_gl.current_state = _gl.LoopState.EXPLORATION
		_gl._exploration_scene.paused = false
		_gl._input(press)
		assert_false(_c.is_paused(), "%s resumes the grind" % press.as_text())
		assert_eq(_gl.current_state, _gl.LoopState.AUTOGRIND, "and its controls are live again: Back stops it, P pauses it")
		assert_true(_gl._exploration_scene.paused, "and the field holds still until the next fight")


func test_it_stays_paused_while_something_else_owns_the_screen() -> void:
	InputLockManager.push_lock("test_dialogue")
	_gl._input(_p())
	InputLockManager.pop_lock("test_dialogue")
	assert_true(_c.is_paused(), "a conversation is not interrupted")
	_gl._input(_p())
	assert_false(_c.is_paused(), "CONTROL: the same press works once it is over")


func test_the_field_keeps_both_buttons_when_no_grind_waits() -> void:
	_c._state = _c.State.IDLE
	assert_false(_gl._is_grind_resume_press(_p()))
	assert_false(_gl._is_grind_resume_press(_select()), "Select still toggles autobattle in the field")
	_gl._autogrind_controller = null
	assert_false(_gl._is_grind_resume_press(_select()), "nor with no session at all")
